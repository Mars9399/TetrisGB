import Foundation

enum GameMode: String, Codable {
    case a = "A-TYPE"
    case b = "B-TYPE"

    var targetLines: Int {
        switch self {
        case .a: return GBRules.aTypeTarget
        case .b: return GBRules.bTypeTarget
        }
    }

    var goalText: String {
        switch self {
        case .a: return "\(targetLines) 行 · 火箭升空"
        case .b: return "\(targetLines) 行 · 清理垃圾"
        }
    }
}

enum GamePhase: Equatable {
    case ready
    case playing
    case clearing
    case gameOver
    case won
}

enum GameEvent {
    case move
    case rotate
    case lock
    case lineClear(Int)
    case levelUp(Int)
    case gameOver
    case win
}

/// 掌机版逻辑核心：固定 60Hz 步进，无锁延迟、无暂存、无硬降、无踢墙。
final class TetrisEngine {
    // MARK: - 对外状态

    let challenge: Challenge?
    var targetLines: Int { challenge?.goal ?? mode.targetLines }
    private(set) var lastClearPoints = 0
    let mode: GameMode
    let startLevel: Int
    let garbageHeight: Int
    /// 场地尺寸（默认 10 × 18 掌机原版，可在主菜单里改）
    let columns: Int
    let rows: Int
    var fieldSize: FieldSize { FieldSize(columns: columns, rows: rows) }

    private(set) var board: [Int8]          // 0 = 空，其余为 PieceKind.rawValue + 1
    private(set) var phase: GamePhase = .ready
    private(set) var score = 0
    private(set) var lines = 0
    private(set) var level: Int
    private(set) var current: PieceKind = .t
    private(set) var rotation = 0
    private(set) var origin = GridPoint(x: 0, y: 0)
    private(set) var nextPiece: PieceKind = .t
    private(set) var clearingRows: [Int] = []
    private(set) var flashOn = false
    private(set) var lastClearCount = 0
    private(set) var softDropActive = false

    var onEvent: ((GameEvent) -> Void)?

    // MARK: - 内部计时

    private var dropCounter = 0
    private var clearTimer = 0
    private var direction = 0
    /// 玩家当前按住的方向（跨方块、跨消行动画保留）
    private var heldDirection = 0
    private var dasTimer = 0
    private var repeatTimer = 0
    private var pendingWin = false
    private var rng: UInt16 = 0xACE1

    // MARK: - 初始化

    init(mode: GameMode, startLevel: Int, garbageHeight: Int = 0, field: FieldSize = .standard, challenge: Challenge? = nil) {
        self.challenge = challenge
        let field = challenge == nil ? field : FieldSize.standard
        let size = FieldSize(columns: field.columns, rows: field.rows)
        self.mode = challenge == nil ? mode : .b
        self.startLevel = max(0, min(challenge?.speed ?? startLevel, 9))
        self.garbageHeight = max(0, min(challenge?.gaps.count ?? garbageHeight, 5))
        self.columns = size.columns
        self.rows = size.rows
        self.level = self.startLevel
        self.board = Array(repeating: 0, count: size.columns * size.rows)
        self.rng = UInt16.random(in: 1...0xFFFE)
    }

    // MARK: - 开局

    func start() {
        board = Array(repeating: 0, count: columns * rows)
        score = 0
        lines = 0
        level = startLevel
        clearingRows = []
        lastClearCount = 0
        pendingWin = false
        dropCounter = 0
        clearTimer = 0
        direction = 0
        dasTimer = 0
        repeatTimer = 0
        softDropActive = false
        heldDirection = 0
        if mode == .b { fillGarbage() }
        nextPiece = randomPiece(avoiding: nil)
        spawnNext()
    }

    /// B-TYPE 起始垃圾：底部若干行，每行随机留一个缺口
    private func fillGarbage() {
        guard garbageHeight > 0 else { return }
        for row in (rows - garbageHeight)..<rows {
            let hole = challenge?.gaps[rows - 1 - row] ?? Int(nextRandom() % UInt16(columns))
            for col in 0..<columns where col != hole {
                board[row * columns + col] = Int8(PieceKind.z.rawValue + 1)
            }
        }
    }

    // MARK: - 每帧推进（1/60 秒）

    func update() {
        switch phase {
        case .clearing:
            clearTimer -= 1
            // 每 4 帧翻转一次闪烁，模拟掌机消行闪光
            flashOn = (clearTimer / 4) % 2 == 0
            if clearTimer <= 0 { finishClear() }
        case .playing:
            updateAutoRepeat()
            dropCounter += 1
            let gravity = GBRules.gravity(forLevel: level)
            let threshold = softDropActive ? min(GBRules.softDropFrames, gravity) : gravity
            if dropCounter >= threshold {
                dropCounter = 0
                stepDown()
            }
        default:
            break
        }
    }

    private func updateAutoRepeat() {
        guard direction != 0 else { return }
        if dasTimer < GBRules.dasDelayFrames {
            dasTimer += 1
            if dasTimer == GBRules.dasDelayFrames {
                // 首次连发正好发生在按住后的第 16 帧
                repeatTimer = 0
                shift(direction)
            }
        } else {
            repeatTimer += 1
            if repeatTimer >= GBRules.dasRepeatFrames {
                repeatTimer = 0
                shift(direction)
            }
        }
    }

    // MARK: - 输入

    func pressHorizontal(_ dir: Int) {
        // 即使在消行动画中也要记住按住方向，新方块出生后继续生效
        heldDirection = dir
        guard phase == .playing else { return }
        direction = dir
        dasTimer = 0
        repeatTimer = 0
        shift(dir)
    }

    func releaseHorizontal(_ dir: Int) {
        if heldDirection == dir { heldDirection = 0 }
        if direction == dir {
            direction = 0
            dasTimer = 0
            repeatTimer = 0
        }
    }

    func setSoftDrop(_ active: Bool, immediate: Bool = false) {
        guard softDropActive != active else { return }
        softDropActive = active
        guard active else { return }
        dropCounter = 0
        // 轻点即下移一格，触底时仍由正常时钟锁定。
        if immediate && phase == .playing {
            let below = GridPoint(x: origin.x, y: origin.y + 1)
            if fits(current, rotation: rotation, at: below) { origin = below }
        }
    }

    /// 掌机 A 键：顺时针
    func rotateCW() { rotate(by: 1) }
    /// 掌机 B 键：逆时针
    func rotateCCW() { rotate(by: -1) }

    private func rotate(by delta: Int) {
        guard phase == .playing else { return }
        let count = current.states.count
        guard count > 1 else { return }
        let candidate = (rotation + delta + count) % count
        if fits(current, rotation: candidate, at: origin) {
            rotation = candidate
            onEvent?(.rotate)
        }
    }

    private func shift(_ dir: Int) {
        guard phase == .playing else { return }
        let target = GridPoint(x: origin.x + dir, y: origin.y)
        if fits(current, rotation: rotation, at: target) {
            origin = target
            onEvent?(.move)
        }
    }

    // MARK: - 下落与锁定

    private func stepDown() {
        let below = GridPoint(x: origin.x, y: origin.y + 1)
        if fits(current, rotation: rotation, at: below) {
            origin = below
        } else {
            lockPiece()
        }
    }

    private func lockPiece() {
        // 软降不跨方块保留：方块落地就释放，新方块必须重新按下方向键才加速
        softDropActive = false
        for cell in current.states[rotation] {
            let x = origin.x + cell.x
            let y = origin.y + cell.y
            guard y >= 0, y < rows, x >= 0, x < columns else { continue }
            board[y * columns + x] = Int8(current.rawValue + 1)
        }
        onEvent?(.lock)

        let full = fullRows()
        guard !full.isEmpty else {
            spawnNext()
            return
        }

        lastClearCount = full.count
        lastClearPoints = GBRules.score(forLines: full.count, level: level)
        score += lastClearPoints
        lines += full.count

        let newLevel = min(GBRules.maxLevel, startLevel + lines / GBRules.linesPerLevel)
        if newLevel != level {
            level = newLevel
            onEvent?(.levelUp(newLevel))
        }
        onEvent?(.lineClear(full.count))

        clearingRows = full
        clearTimer = GBRules.lineClearFrames
        flashOn = true
        phase = .clearing
        pendingWin = lines >= targetLines
    }

    private func finishClear() {
        removeRows(clearingRows)
        clearingRows = []
        flashOn = false
        if pendingWin {
            phase = .won
            onEvent?(.win)
        } else {
            spawnNext()
        }
    }

    private func removeRows(_ rowsToClear: [Int]) {
        let set = Set(rowsToClear)
        var newBoard = [Int8](repeating: 0, count: columns * rows)
        var writeRow = rows - 1
        for readRow in stride(from: rows - 1, through: 0, by: -1) {
            if set.contains(readRow) { continue }
            for col in 0..<columns {
                newBoard[writeRow * columns + col] = board[readRow * columns + col]
            }
            writeRow -= 1
        }
        board = newBoard
    }

    private func spawnNext() {
        current = nextPiece
        nextPiece = randomPiece(avoiding: current)
        rotation = 0
        // 按包围盒居中出生：10 列时正好复现掌机的 3 / 3 / 4 列
        origin = GridPoint(x: max(0, (columns - current.boxWidth) / 2), y: 0)
        dropCounter = 0
        direction = heldDirection
        dasTimer = 0
        repeatTimer = 0
        phase = .playing
        if !fits(current, rotation: 0, at: origin) {
            phase = .gameOver
            onEvent?(.gameOver)
        }
    }

    // MARK: - 判定

    private func fullRows() -> [Int] {
        var result: [Int] = []
        for row in 0..<rows {
            var full = true
            for col in 0..<columns where board[row * columns + col] == 0 {
                full = false
                break
            }
            if full { result.append(row) }
        }
        return result
    }

    func fits(_ kind: PieceKind, rotation: Int, at point: GridPoint) -> Bool {
        for cell in kind.states[rotation] {
            let x = point.x + cell.x
            let y = point.y + cell.y
            if x < 0 || x >= columns { return false }
            if y >= rows { return false }
            if y < 0 { continue }
            if board[y * columns + x] != 0 { return false }
        }
        return true
    }

    /// 当前方块占据的绝对坐标
    var currentCells: [GridPoint] {
        current.states[rotation].map { GridPoint(x: origin.x + $0.x, y: origin.y + $0.y) }
    }

    /// 幽灵落点（现代辅助，默认关闭）
    var ghostCells: [GridPoint] {
        guard phase == .playing else { return [] }
        var y = origin.y
        while fits(current, rotation: rotation, at: GridPoint(x: origin.x, y: y + 1)) { y += 1 }
        guard y != origin.y else { return [] }
        return current.states[rotation].map { GridPoint(x: origin.x + $0.x, y: y + $0.y) }
    }

    // MARK: - 随机

    /// 掌机式的 16 位线性反馈移位寄存器，附加"不连续重复同一块"的约束
    private func nextRandom() -> UInt16 {
        let bit = (rng & 1) ^ ((rng >> 2) & 1) ^ ((rng >> 3) & 1) ^ ((rng >> 5) & 1)
        rng = (rng >> 1) | (bit << 15)
        return rng
    }

    private func randomPiece(avoiding: PieceKind?) -> PieceKind {
        for _ in 0..<8 {
            let value = Int(nextRandom() % 7)
            if let avoid = avoiding, value == avoid.rawValue { continue }
            return PieceKind(rawValue: value) ?? .t
        }
        return .t
    }

    #if DEBUG
    /// 仅用于截图自检：铺一个中局盘面
    func debugLoadDemo() {
        let patterns: [[Int]] = [
            [1, 2, 3, 4, 5, 6, 7, 1, 2],
            [3, 4, 5, 6, 7, 1, 2, 3, 4],
            [5, 6, 7, 1, 2, 3, 4, 5, 6],
            [2, 3, 4, 5, 6, 7, 1, 2, 3],
            [6, 7, 1, 2, 3, 4, 5, 6, 7]
        ]
        for (index, values) in patterns.enumerated() {
            let row = rows - 1 - index
            guard row >= 0 else { break }
            // 最右一列留空，避免铺出"满行却不消"的假象
            for (col, value) in values.enumerated() where col < columns - 1 {
                board[row * columns + col] = Int8(value)
            }
        }
        score = 12480
        lines = 24
        level = max(startLevel, 2)
    }

    /// 测试用：直接摆放盘面与当前方块
    func debugLoad(rowsFromBottom: [[Int8]], piece: PieceKind, rotation: Int, x: Int, y: Int) {
        board = Array(repeating: 0, count: columns * rows)
        for (index, row) in rowsFromBottom.enumerated() {
            let target = rows - 1 - index
            for (col, value) in row.enumerated() where col < columns {
                board[target * columns + col] = value
            }
        }
        current = piece
        self.rotation = rotation
        origin = GridPoint(x: x, y: y)
        phase = .playing
        dropCounter = 0
    }

    /// 测试用：直接设定已消行数
    func debugSetLines(_ value: Int) {
        lines = value
    }
    #endif
}
