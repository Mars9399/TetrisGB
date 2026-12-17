import SwiftUI
import UIKit

/// 每帧渲染所需的快照
struct RenderState: Equatable {
    var cells: [Int8] = Array(repeating: 0, count: GBRules.columns * GBRules.rows)
    var columns: Int = GBRules.columns
    var rows: Int = GBRules.rows
    var activeCells: [GridPoint] = []
    var activeKind: PieceKind = .t
    var ghostCells: [GridPoint] = []
    var nextKind: PieceKind = .t
    var score: Int = 0
    var level: Int = 0
    var lines: Int = 0
    var phase: GamePhase = .ready
    var clearingRows: [Int] = []
    var flashOn: Bool = false
    var mode: GameMode = .a
    var target: Int = GBRules.aTypeTarget
}

/// CADisplayLink 会强引用 target，直接用 ViewModel 当 target 会形成
/// ViewModel → link → ViewModel 的循环，deinit 永远不执行。用弱代理转发。
@MainActor
private final class DisplayLinkProxy: NSObject {
    weak var owner: GameViewModel?

    @objc func tick(_ link: CADisplayLink) {
        owner?.handleFrame(link)
    }
}

struct ClearToast: Equatable, Identifiable {
    let id = UUID()
    let count: Int
    let points: Int

    var title: String {
        switch count {
        case 1: return "SINGLE"
        case 2: return "DOUBLE"
        case 3: return "TRIPLE"
        default: return "TETRIS"
        }
    }
}

@MainActor
final class GameViewModel: NSObject, ObservableObject {
    enum Screen: Equatable {
        case menu
        case game
    }

    @Published private(set) var screen: Screen = .menu
    @Published private(set) var render = RenderState()
    @Published private(set) var isPaused = false
    @Published private(set) var toast: ClearToast?
    @Published private(set) var bestA: Int
    @Published private(set) var bestB: Int

    @Published var skin: Skin {
        didSet { UserDefaults.standard.set(skin.rawValue, forKey: Keys.skin) }
    }
    @Published var ghostEnabled: Bool {
        didSet { UserDefaults.standard.set(ghostEnabled, forKey: Keys.ghost) }
    }
    @Published var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: Keys.music)
            Chiptune.shared.musicEnabled = musicEnabled && screen == .game && !isPaused
        }
    }
    @Published var sfxEnabled: Bool {
        didSet { UserDefaults.standard.set(sfxEnabled, forKey: Keys.sfx) }
    }
    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics) }
    }
    /// 掌机壳体颜色（主菜单可设置）
    @Published var consoleColor: ConsoleColor {
        didSet { UserDefaults.standard.set(consoleColor.rawValue, forKey: Keys.consoleColor) }
    }
    /// 场地列数（主菜单可改，下一局生效）
    @Published var fieldColumns: Int {
        didSet { UserDefaults.standard.set(fieldColumns, forKey: Keys.columns) }
    }
    /// 场地行数
    @Published var fieldRows: Int {
        didSet { UserDefaults.standard.set(fieldRows, forKey: Keys.rows) }
    }

    var fieldSize: FieldSize {
        FieldSize(columns: fieldColumns, rows: fieldRows)
    }

    private enum Keys {
        static let skin = "gb.skin"
        static let ghost = "gb.ghost"
        static let music = "gb.music"
        static let sfx = "gb.sfx"
        static let legacySound = "gb.sound"
        static let haptics = "gb.haptics"
        static let bestA = "gb.best.a"
        static let bestB = "gb.best.b"
        static let columns = "gb.field.columns"
        static let rows = "gb.field.rows"
        static let consoleColor = "gb.consoleColor"
        // 模拟器截图配置（通过 PlistBuddy 预写入 UserDefaults，避免 simctl launch 参数不推前台）
        static let ssAutostart = "gb.screenshot.autostart"
        static let ssColor = "gb.screenshot.color"
        static let ssField = "gb.screenshot.field"
        static let ssDemo = "gb.screenshot.demo"
        static let ssGameOver = "gb.screenshot.gameover"
        static let ssWin = "gb.screenshot.win"
        static let ssToast = "gb.screenshot.toast"
        static let ssPause = "gb.screenshot.pause"
    }

    private var engine: TetrisEngine?
    private var displayLink: CADisplayLink?
    private var clockProxy: DisplayLinkProxy?
    /// 防止 RootView.onAppear 重入时排出多个延迟自动开局任务
    private var autostartScheduled = false
    private var lastTimestamp: CFTimeInterval = 0
    private var accumulator: Double = 0
    private let stepDuration: Double = 1.0 / 60.0
    private var toastTask: Task<Void, Never>?
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)

    override init() {
        let defaults = UserDefaults.standard
        let storedSkin = defaults.string(forKey: Keys.skin).flatMap(Skin.init(rawValue:)) ?? .modern
        skin = storedSkin
        ghostEnabled = defaults.bool(forKey: Keys.ghost)
        // 旧版本的单一“音效”开关迁移成音乐 / 音效两个开关
        let legacy = defaults.object(forKey: Keys.legacySound) as? Bool
        musicEnabled = defaults.object(forKey: Keys.music) as? Bool ?? legacy ?? true
        sfxEnabled = defaults.object(forKey: Keys.sfx) as? Bool ?? legacy ?? true
        hapticsEnabled = defaults.object(forKey: Keys.haptics) as? Bool ?? true
        bestA = defaults.integer(forKey: Keys.bestA)
        bestB = defaults.integer(forKey: Keys.bestB)
        let storedColumns = defaults.object(forKey: Keys.columns) as? Int ?? FieldSize.standard.columns
        let storedRows = defaults.object(forKey: Keys.rows) as? Int ?? FieldSize.standard.rows
        let size = FieldSize(columns: storedColumns, rows: storedRows)
        fieldColumns = size.columns
        fieldRows = size.rows
        let storedConsoleColor = defaults.string(forKey: Keys.consoleColor).flatMap(ConsoleColor.init(rawValue:))
        consoleColor = storedConsoleColor ?? .yellow

        // 模拟器截图配置只在 DEBUG 生效：gb.screenshot.* 键优先于普通用户设置。
        // Release 不读取，并清掉 DEBUG 安装可能留下的残留键，避免污染正式包。
        #if DEBUG
        if let raw = defaults.string(forKey: Keys.ssColor), let color = ConsoleColor(rawValue: raw) {
            consoleColor = color
        }
        if let raw = defaults.string(forKey: Keys.ssField) {
            let parts = raw.split(separator: "x")
            if parts.count == 2, let c = Int(parts[0]), let r = Int(parts[1]) {
                let size = FieldSize(columns: c, rows: r)
                fieldColumns = size.columns
                fieldRows = size.rows
            }
        }
        #else
        GameViewModel.clearScreenshotKeys()
        #endif

        super.init()
        lightImpact.prepare()
        rigidImpact.prepare()
    }

    deinit {
        displayLink?.invalidate()
    }

    // MARK: - 流程控制

    @Published private(set) var completed = min(Challenge.stages.count, max(0, UserDefaults.standard.integer(forKey: "gb.challenge.completed")))
    var challenge: Challenge? { engine?.challenge }
    var modeTitle: String { challenge.map { "第\($0.id)关" } ?? render.mode.rawValue }
    var currentBest: Int {
        if let challenge { return UserDefaults.standard.integer(forKey: challenge.recordKey) }
        return render.mode == .a ? bestA : bestB
    }

    func play(_ stage: Challenge) {
        guard stage.id <= completed + 1 else { return }
        startGame(mode: .b, level: stage.speed, height: stage.gaps.count, challenge: stage)
    }

    func startGame(mode: GameMode, level: Int, height: Int, field: FieldSize? = nil, challenge: Challenge? = nil) {
        stopClock()
        let size = field ?? fieldSize
        let engine = TetrisEngine(mode: mode, startLevel: level, garbageHeight: height, field: size, challenge: challenge)
        engine.onEvent = { [weak self] event in
            self?.handle(event)
        }
        self.engine = engine
        engine.start()
        render = snapshot()
        screen = .game
        isPaused = false
        toast = nil
        toastTask?.cancel()
        toastTask = nil
        lastPhase = .playing
        UIApplication.shared.isIdleTimerDisabled = true
        startClock()
        // musicEnabled 的 didSet 已经会 start/stop，不必再显式调 startMusic()
        Chiptune.shared.musicEnabled = musicEnabled
    }

    func restart() {
        guard let engine else { return }
        startGame(
            mode: engine.mode,
            level: engine.startLevel,
            height: engine.garbageHeight,
            field: engine.fieldSize, challenge: engine.challenge
        )
    }

    func togglePause() {
        guard screen == .game, let engine, engine.phase == .playing || engine.phase == .clearing else { return }
        isPaused.toggle()
        if isPaused {
            stopClock()
            Chiptune.shared.musicEnabled = false
        } else {
            startClock()
            Chiptune.shared.musicEnabled = musicEnabled
        }
    }

    func exitToMenu() {
        stopClock()
        engine = nil
        isPaused = false
        toast = nil
        toastTask?.cancel()
        toastTask = nil
        screen = .menu
        UIApplication.shared.isIdleTimerDisabled = false
        Chiptune.shared.musicEnabled = false
    }

    func handleScenePhase(_ phase: ScenePhase) {
        if phase != .active && screen == .game && !isPaused {
            togglePause()
        }
    }

    /// 仅用于模拟器截图自检：`--autostart` / `--demo` / `--pause` / `--gameover` / `--win` / `--dmg`
    /// 也支持 `SIMCTL_CHILD_*` 环境变量（部分 simctl 版本可用）以及 UserDefaults 中的 `gb.screenshot.*`。
    func handleLaunchArguments() {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        let args = ProcessInfo.processInfo.arguments
        let defaults = UserDefaults.standard
        func hasArg(_ flag: String) -> Bool { args.contains(flag) }
        func hasEnv(_ key: String) -> Bool { env[key] != nil }
        func hasSS(_ key: String) -> Bool { defaults.bool(forKey: key) }

        if hasArg("--dmg") { skin = .dmg }
        if hasArg("--modern") { skin = .modern }
        // --color / SIMCTL_CHILD_COLOR / gb.screenshot.color 强制指定壳体颜色（init 已处理，此处兜底）
        let colorRaw = (hasArg("--color") && args.count > args.firstIndex(of: "--color")! + 1)
            ? args[args.firstIndex(of: "--color")! + 1]
            : env["SIMCTL_CHILD_COLOR"] ?? defaults.string(forKey: Keys.ssColor)
        if let raw = colorRaw, let color = ConsoleColor(rawValue: raw) {
            consoleColor = color
        }
        // --field / SIMCTL_CHILD_FIELD / gb.screenshot.field 强制指定场地尺寸（init 已处理）
        let fieldRaw = (hasArg("--field") && args.count > args.firstIndex(of: "--field")! + 1)
            ? args[args.firstIndex(of: "--field")! + 1]
            : env["SIMCTL_CHILD_FIELD"] ?? defaults.string(forKey: Keys.ssField)
        if let raw = fieldRaw {
            let parts = raw.split(separator: "x")
            if parts.count == 2, let c = Int(parts[0]), let r = Int(parts[1]) {
                let size = FieldSize(columns: c, rows: r)
                fieldColumns = size.columns
                fieldRows = size.rows
            }
        }
        if hasArg("--padtest") {
            let pad = ControlPadView(frame: CGRect(x: 0, y: 0, width: 374, height: 220.5))
            pad.layoutIfNeeded()
            NSLog("[PADTEST] geometry: %@", pad.debugDescribeGeometry())
            NSLog("[PADTEST] regions: %@", pad.debugVerifyRegions().joined(separator: " | "))
            NSLog("[PADTEST] dispatch: %@", pad.debugVerifyDispatch().joined(separator: " | "))
        }
        let autostart = hasArg("--autostart") || hasEnv("SIMCTL_CHILD_AUTOSTART") || hasSS(Keys.ssAutostart)
        guard autostart, screen == .menu, !autostartScheduled else {
            // 没自动开局也要消费掉截图配置键，否则 gb.screenshot.color 会一直覆盖用户设置。
            // 已经有开局任务在排队时交给它清理，避免提前把配置读没了。
            if !autostartScheduled { GameViewModel.clearScreenshotKeys() }
            return
        }
        // onAppear 可能重入，只排一个延迟开局任务
        autostartScheduled = true

        // 若通过 UserDefaults 自动开始，先让 MenuView 完成呈现并激活前台，再切到游戏界面
        let isScreenshotMode = hasSS(Keys.ssAutostart)
        let startMode: GameMode = (hasArg("--win") || hasEnv("SIMCTL_CHILD_WIN") || hasSS(Keys.ssWin)) ? .b : .a
        let loadDemo = hasArg("--demo") || hasEnv("SIMCTL_CHILD_DEMO") || hasSS(Keys.ssDemo)
        let loadGameOver = hasArg("--gameover") || hasEnv("SIMCTL_CHILD_GAMEOVER") || hasSS(Keys.ssGameOver)
        let loadWin = hasArg("--win") || hasEnv("SIMCTL_CHILD_WIN") || hasSS(Keys.ssWin)
        let showToast = hasArg("--toast") || hasEnv("SIMCTL_CHILD_TOAST") || hasSS(Keys.ssToast)
        let pauseAfter = hasArg("--pause") || hasEnv("SIMCTL_CHILD_PAUSE") || hasSS(Keys.ssPause)
        Task { @MainActor in
            if isScreenshotMode {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            // 延迟期间玩家可能已经手动开局了，不要覆盖正在进行的一局
            guard self.screen == .menu else {
                GameViewModel.clearScreenshotKeys()
                return
            }
            self.startGame(mode: startMode, level: 5, height: 0)

            if loadDemo {
                self.engine?.debugLoadDemo()
            }
            if loadGameOver {
                var rows = [[Int8]](repeating: [Int8](repeating: 0, count: 10), count: 14)
                for i in 0..<4 {
                    var row = [Int8](repeating: 1, count: 10)
                    row[i % 2 == 0 ? 3 : 6] = 0
                    rows.append(row)
                }
                self.engine?.debugLoad(rowsFromBottom: rows, piece: .o, rotation: 0, x: 4, y: 14)
            }
            if loadWin {
                self.engine?.debugSetLines(24)
                self.engine?.debugLoad(rowsFromBottom: [[1, 1, 1, 0, 0, 1, 1, 1, 1, 1]], piece: .o, rotation: 0, x: 3, y: 16)
            }
            self.render = self.snapshot()
            if showToast {
                self.toast = ClearToast(count: 4, points: 1200)
            }
            if pauseAfter { self.togglePause() }
            // 消费掉截图配置键，避免影响下一次正常启动
            GameViewModel.clearScreenshotKeys()
        }
        #endif
    }

    /// 清掉 gb.screenshot.* 调试键（截图脚本预写的），不影响用户自己的设置
    private static func clearScreenshotKeys() {
        let defaults = UserDefaults.standard
        [Keys.ssAutostart, Keys.ssColor, Keys.ssField, Keys.ssDemo,
         Keys.ssGameOver, Keys.ssWin, Keys.ssToast, Keys.ssPause]
            .forEach { defaults.removeObject(forKey: $0) }
    }

    // MARK: - 输入

    func pressLeft() { applyInput { $0.pressHorizontal(-1) } }
    func releaseLeft() { engine?.releaseHorizontal(-1) }
    func pressRight() { applyInput { $0.pressHorizontal(1) } }
    func releaseRight() { engine?.releaseHorizontal(1) }
    func setSoftDrop(_ active: Bool) {
        if active { applyInput { $0.setSoftDrop(true, immediate: true) } }
        else { engine?.setSoftDrop(false) }
    }

    private func applyInput(_ action: (TetrisEngine) -> Void) {
        guard let engine, !isPaused else { return }
        action(engine)
        publishChanges()
    }

    private func publishChanges() {
        let next = snapshot()
        if render != next { render = next }
    }
    func rotateCW() { applyInput { $0.rotateCW() } }
    func rotateCCW() { applyInput { $0.rotateCCW() } }

    // MARK: - 时钟

    private func startClock() {
        guard displayLink == nil else {
            displayLink?.isPaused = false
            return
        }
        let proxy = DisplayLinkProxy()
        proxy.owner = self
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        link.add(to: .main, forMode: .common)
        clockProxy = proxy
        displayLink = link
        lastTimestamp = 0
        accumulator = 0
    }

    private func stopClock() {
        displayLink?.invalidate()
        displayLink = nil
        clockProxy = nil
        lastTimestamp = 0
        accumulator = 0
    }

    @objc fileprivate func handleFrame(_ link: CADisplayLink) {
        guard engine != nil, !isPaused else { return }
        if lastTimestamp == 0 {
            lastTimestamp = link.timestamp
            return
        }
        accumulator += link.timestamp - lastTimestamp
        lastTimestamp = link.timestamp
        // 最多补 4 帧，避免卡顿后一次性追赶
        var steps = 0
        while accumulator >= stepDuration && steps < 4 {
            accumulator -= stepDuration
            engine?.update()
            steps += 1
        }
        if steps > 0 {
            // 只在内容真的变了才发布：Lv0 每 53 帧才落一格，
            // 差分后省掉绝大多数无谓的 SwiftUI 视图树刷新和 Canvas 全量重绘。
            publishChanges()
            checkTerminalState()
        }
    }

    private var lastPhase: GamePhase = .ready

    private func checkTerminalState() {
        guard let engine else { return }
        if engine.phase != lastPhase {
            lastPhase = engine.phase
            if engine.phase == .gameOver || engine.phase == .won {
                stopClock()
                Chiptune.shared.musicEnabled = false
                saveBest(engine)
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    private func saveBest(_ engine: TetrisEngine) {
        if let stage = engine.challenge {
            let defaults = UserDefaults.standard
            if engine.score > defaults.integer(forKey: stage.recordKey) {
                defaults.set(engine.score, forKey: stage.recordKey)
            }
            if engine.phase == .won && stage.id > completed {
                completed = stage.id
                defaults.set(completed, forKey: "gb.challenge.completed")
            }
            return
        }
        switch engine.mode {
        case .a:
            if engine.score > bestA {
                bestA = engine.score
                UserDefaults.standard.set(bestA, forKey: Keys.bestA)
            }
        case .b:
            if engine.score > bestB {
                bestB = engine.score
                UserDefaults.standard.set(bestB, forKey: Keys.bestB)
            }
        }
    }

    // MARK: - 事件反馈

    private func handle(_ event: GameEvent) {
        switch event {
        case .lock:
            if hapticsEnabled { rigidImpact.impactOccurred(intensity: 0.55) }
            playSFX(.lock)
        case .lineClear(let count):
            if hapticsEnabled { lightImpact.impactOccurred(intensity: 0.9) }
            playSFX(.clear(count))
            showToast(count: count)
        case .levelUp:
            playSFX(.levelUp)
        case .gameOver:
            if hapticsEnabled {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            playSFX(.gameOver)
        case .win:
            if hapticsEnabled {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            playSFX(.win)
        case .move, .rotate:
            break
        }
    }

    private func playSFX(_ sfx: Chiptune.SFX) {
        guard sfxEnabled else { return }
        Chiptune.shared.play(sfx)
    }

    private func showToast(count: Int) {
        guard let engine else { return }
        let points = engine.lastClearPoints
        toast = ClearToast(count: count, points: points)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.toast = nil }
        }
    }

    // MARK: - 快照

    private func snapshot() -> RenderState {
        guard let engine else { return RenderState() }
        var state = RenderState()
        state.cells = engine.board
        state.columns = engine.columns
        state.rows = engine.rows
        state.activeCells = engine.currentCells
        state.activeKind = engine.current
        state.ghostCells = ghostEnabled ? engine.ghostCells : []
        state.nextKind = engine.nextPiece
        state.score = engine.score
        state.level = engine.level
        state.lines = engine.lines
        state.phase = engine.phase
        state.clearingRows = engine.clearingRows
        state.flashOn = engine.flashOn
        state.mode = engine.mode
        state.target = engine.targetLines
        return state
    }
}
