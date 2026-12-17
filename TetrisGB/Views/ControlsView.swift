import SwiftUI
import UIKit

enum Haptics {
    private static let generator = UIImpactFeedbackGenerator(style: .light)
    static func tap() {
        generator.impactOccurred(intensity: 0.5)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// 把 SwiftUI Color 转成 UIColor。不要命名为 `init(_:)`，否则会覆盖系统 API 导致递归崩溃。
    convenience init(swiftUIColor color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        let uiColor = UIColor(color)
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(red: r, green: g, blue: b, alpha: a)
    }
}

/// 控制区：用 UIKit 触摸事件实现，不用 SwiftUI 手势。
/// 原因：SwiftUI 的 DragGesture 在父视图每帧刷新时可能被取消、丢失 onEnded，
/// 导致软降卡在开启、连点被吞；UIKit 的 touchesBegan/Moved/Ended/Cancelled 可靠得多，
/// 并且天然支持多指（按住方向的同时点旋转键）。
struct ControlPad: UIViewRepresentable {
    var consoleColor: ConsoleColor
    var hapticsEnabled: Bool
    var onLeft: (Bool) -> Void
    var onRight: (Bool) -> Void
    var onDown: (Bool) -> Void
    var onRotateCW: () -> Void
    var onRotateCCW: () -> Void

    func makeUIView(context: Context) -> ControlPadView {
        let view = ControlPadView()
        view.hapticsEnabled = hapticsEnabled
        view.consoleColor = consoleColor
        view.onLeft = onLeft
        view.onRight = onRight
        view.onDown = onDown
        view.onRotateCW = onRotateCW
        view.onRotateCCW = onRotateCCW
        return view
    }

    func updateUIView(_ uiView: ControlPadView, context: Context) {
        if uiView.consoleColor != consoleColor {
            uiView.consoleColor = consoleColor
            uiView.updateButtonColors()
        }
        uiView.hapticsEnabled = hapticsEnabled
        uiView.onLeft = onLeft
        uiView.onRight = onRight
        uiView.onDown = onDown
        uiView.onRotateCW = onRotateCW
        uiView.onRotateCCW = onRotateCCW
    }
}

final class ControlPadView: UIView {
    enum Target: Hashable {
        case up, left, right, down, a, b
    }

    var hapticsEnabled = true
    var consoleColor: ConsoleColor = .yellow
    var onLeft: ((Bool) -> Void)?
    var onRight: ((Bool) -> Void)?
    var onDown: ((Bool) -> Void)?
    var onRotateCW: (() -> Void)?
    var onRotateCCW: (() -> Void)?

    // MARK: - 几何

    /// 按键整体缩放系数（1.0 = 原始大小）
    static let scale: CGFloat = 0.70
    /// 整组按键在控制区里的上移量
    private let verticalLift: CGFloat = 18

    /// 微调：方向键整体右移 2mm、A/B 换向键左移 1mm。
    /// 以 1pt = 1/163 inch 计，2mm ≈ 12.8pt、1mm ≈ 6.4pt。
    private let padShiftX: CGFloat = 12.8
    private let abShiftX: CGFloat = -6.4

    /// 十字区包围盒（4 个圆钮占的正方形）
    private(set) var padRect: CGRect = .zero
    private(set) var padCenter: CGPoint = .zero
    private(set) var buttonDiameter: CGFloat = 0
    private(set) var buttonOffset: CGFloat = 0
    /// 固定顺序，便于命中判定与自检复现
    private(set) var dPadButtons: [(target: Target, center: CGPoint)] = []

    private(set) var aRect: CGRect = .zero
    private(set) var bRect: CGRect = .zero
    private(set) var aCenter: CGPoint = .zero
    private(set) var bCenter: CGPoint = .zero

    /// 圆钮以外的空白（中心孔、四角）也算有效区域：按最近的圆钮判定，避免出现"死区"
    private var padHitRadius: CGFloat { padRect.width / 2 + 8 }

    private var touchTargets: [UITouch: Target] = [:]
    private var pressCounts: [Target: Int] = [:]
    private var activeDPad: Target?

    private let aButton = UIView()
    private let bButton = UIView()
    private let aLetter = UILabel()
    private let bLetter = UILabel()
    private let aGlyph = UIImageView()
    private let bGlyph = UIImageView()

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true
        setupButton(aButton, letter: aLetter, glyph: aGlyph, title: "A", symbol: "arrow.clockwise", filled: true)
        setupButton(bButton, letter: bLetter, glyph: bGlyph, title: "B", symbol: "arrow.counterclockwise", filled: false)
        addSubview(aButton)
        addSubview(bButton)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func setupButton(_ button: UIView, letter: UILabel, glyph: UIImageView, title: String, symbol: String, filled: Bool) {
        button.isUserInteractionEnabled = false
        updateButtonAppearance(button, letter: letter, glyph: glyph, title: title, symbol: symbol, filled: filled)
    }

    private func updateButtonAppearance(_ button: UIView, letter: UILabel, glyph: UIImageView, title: String, symbol: String, filled: Bool) {
        let ink = UIColor(swiftUIColor: consoleColor.ink)
        let face = UIColor(swiftUIColor: consoleColor.buttonFace)
        let edge = UIColor(swiftUIColor: consoleColor.buttonEdge)

        button.backgroundColor = filled ? ink : face
        button.layer.borderWidth = filled ? 0 : 1.4
        button.layer.borderColor = edge.cgColor
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.14
        button.layer.shadowRadius = 7
        button.layer.shadowOffset = CGSize(width: 0, height: 4)

        letter.text = title
        letter.textAlignment = .center
        letter.textColor = filled ? .white : ink
        letter.isUserInteractionEnabled = false

        glyph.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold)
        )?.withTintColor(filled ? UIColor.white.withAlphaComponent(0.6) : UIColor(swiftUIColor: consoleColor.inkTertiary), renderingMode: .alwaysOriginal)
        glyph.contentMode = .center
        glyph.isUserInteractionEnabled = false
    }

    func updateButtonColors() {
        updateButtonAppearance(aButton, letter: aLetter, glyph: aGlyph, title: "A", symbol: "arrow.clockwise", filled: true)
        updateButtonAppearance(bButton, letter: bLetter, glyph: bGlyph, title: "B", symbol: "arrow.counterclockwise", filled: false)
        setNeedsDisplay()
    }

    // MARK: - 布局

    override func layoutSubviews() {
        super.layoutSubviews()
        // 保持圆心间距，向四周扩展按钮，避免挤到 A/B。
        let base = min(bounds.height, bounds.width * 0.52) * Self.scale / 2.48
        guard base > 0 else { return }
        let diameter = base * 1.10
        let offset = base * 0.85
        let footprint = offset * 2 + diameter

        // 方向键贴近左边一点（左手拇指更容易够到），A/B 收得稍多，两组都不贴屏幕边
        let padInset = bounds.width * 0.03 + padShiftX - (diameter - base) / 2
        let inset = bounds.width * 0.07

        buttonDiameter = diameter
        buttonOffset = offset
        let centerY = max(bounds.midY - verticalLift, footprint / 2 + 8)
        padRect = CGRect(x: padInset, y: centerY - footprint / 2, width: footprint, height: footprint)
        padCenter = CGPoint(x: padInset + footprint / 2, y: centerY)
        dPadButtons = [
            (.left, CGPoint(x: padCenter.x - offset, y: padCenter.y)),
            (.right, CGPoint(x: padCenter.x + offset, y: padCenter.y)),
            (.down, CGPoint(x: padCenter.x, y: padCenter.y + offset)),
            (.up, CGPoint(x: padCenter.x, y: padCenter.y - offset))
        ]

        // A / B 仍按屏宽 59% 作为参考尺寸，同样乘以 scale
        let ref = min(bounds.height, bounds.width * 0.59) * Self.scale
        let aDiameter = ref * 0.420
        let bDiameter = ref * 0.375
        let rightEdge = bounds.width - inset + abShiftX
        aCenter = CGPoint(x: rightEdge - aDiameter / 2, y: centerY - ref * 0.125)
        bCenter = CGPoint(x: aCenter.x - ref * 0.330, y: aCenter.y + ref * 0.305)
        aRect = CGRect(x: aCenter.x - aDiameter / 2, y: aCenter.y - aDiameter / 2, width: aDiameter, height: aDiameter)
        bRect = CGRect(x: bCenter.x - bDiameter / 2, y: bCenter.y - bDiameter / 2, width: bDiameter, height: bDiameter)

        layoutButton(aButton, letter: aLetter, glyph: aGlyph, rect: aRect)
        layoutButton(bButton, letter: bLetter, glyph: bGlyph, rect: bRect)
        setNeedsDisplay()
    }

    private func layoutButton(_ button: UIView, letter: UILabel, glyph: UIImageView, rect: CGRect) {
        button.frame = rect
        button.layer.cornerRadius = rect.width / 2
        button.layer.shadowPath = UIBezierPath(ovalIn: button.bounds).cgPath
        let letterHeight = rect.width * 0.42
        letter.frame = CGRect(
            x: 0,
            y: rect.height / 2 - rect.height * 0.07 - letterHeight / 2,
            width: rect.width,
            height: letterHeight
        )
        letter.font = Self.roundedFont(size: rect.width * 0.34, weight: .heavy)
        glyph.frame = CGRect(
            x: 0,
            y: rect.height / 2 + rect.height * 0.03,
            width: rect.width,
            height: rect.height * 0.24
        )
    }

    private static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    // MARK: - 绘制 4 个圆钮

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), buttonDiameter > 0 else { return }
        let radius = buttonDiameter / 2
        let ink = UIColor(swiftUIColor: consoleColor.ink)
        let inkTertiary = UIColor(swiftUIColor: consoleColor.inkTertiary)
        let face = UIColor(swiftUIColor: consoleColor.buttonFace)
        let edge = UIColor(swiftUIColor: consoleColor.buttonEdge)

        for button in dPadButtons {
            let circle = CGRect(
                x: button.center.x - radius,
                y: button.center.y - radius,
                width: buttonDiameter,
                height: buttonDiameter
            )
            let isActive = activeDPad == button.target

            // 底色 + 投影
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: isActive ? 1 : 3),
                blur: isActive ? 3 : 6,
                color: UIColor.black.withAlphaComponent(isActive ? 0.06 : 0.10).cgColor
            )
            ctx.setFillColor(face.cgColor)
            ctx.fillEllipse(in: circle)
            ctx.restoreGState()

            // 竖向渐变
            ctx.saveGState()
            ctx.addEllipse(in: circle)
            ctx.clip()
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    face.cgColor,
                    isActive ? UIColor(swiftUIColor: consoleColor.buttonEdge).withAlphaComponent(0.45).cgColor : UIColor(swiftUIColor: consoleColor.buttonEdge).withAlphaComponent(0.18).cgColor
                ] as CFArray,
                locations: [0, 1]
            ) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: button.center.x, y: circle.minY),
                    end: CGPoint(x: button.center.x, y: circle.maxY),
                    options: []
                )
            }
            ctx.restoreGState()

            // 描边
            ctx.addEllipse(in: circle.insetBy(dx: 0.5, dy: 0.5))
            ctx.setStrokeColor(edge.cgColor)
            ctx.setLineWidth(1.2)
            ctx.strokePath()

            // 三角形方向指示（重心对准圆心）
            let triangle = trianglePath(
                center: button.center,
                height: buttonDiameter * 0.17,
                direction: button.target
            )
            triangle.lineJoinStyle = .round
            triangle.lineWidth = buttonDiameter * 0.055
            let tint = isActive ? ink.withAlphaComponent(0.62) : inkTertiary
            tint.setFill()
            tint.setStroke()
            triangle.fill()
            triangle.stroke()
        }
    }

    /// 等边三角形，顶点朝向 target，重心落在 center
    private func trianglePath(center: CGPoint, height h: CGFloat, direction: Target) -> UIBezierPath {
        let w = h * 0.80
        let b = h * 0.5
        let points: [CGPoint]
        switch direction {
        case .up:
            points = [CGPoint(x: 0, y: -h), CGPoint(x: w, y: b), CGPoint(x: -w, y: b)]
        case .down:
            points = [CGPoint(x: 0, y: h), CGPoint(x: w, y: -b), CGPoint(x: -w, y: -b)]
        case .left:
            points = [CGPoint(x: -h, y: 0), CGPoint(x: b, y: w), CGPoint(x: b, y: -w)]
        case .right:
            points = [CGPoint(x: h, y: 0), CGPoint(x: -b, y: w), CGPoint(x: -b, y: -w)]
        case .a, .b:
            points = []
        }
        let path = UIBezierPath()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: center.x + first.x, y: center.y + first.y))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: center.x + point.x, y: center.y + point.y))
        }
        path.close()
        return path
    }

    // MARK: - 命中判定

    func target(at point: CGPoint) -> Target? {
        // A / B 两圆之间有重叠，取圆心更近的那个，避免斜向误触
        let da = hypot(point.x - aCenter.x, point.y - aCenter.y) - aRect.width / 2
        let db = hypot(point.x - bCenter.x, point.y - bCenter.y) - bRect.width / 2
        if da <= 6 || db <= 6 {
            return da <= db ? .a : .b
        }

        // 十字区：圆钮之间的缝和中心孔不设死区，按最近的圆钮判定
        guard hypot(point.x - padCenter.x, point.y - padCenter.y) <= padHitRadius else { return nil }
        var nearest: Target?
        var nearestDistance = CGFloat.greatestFiniteMagnitude
        for button in dPadButtons {
            let distance = hypot(point.x - button.center.x, point.y - button.center.y)
            if distance < nearestDistance {
                nearestDistance = distance
                nearest = button.target
            }
        }
        return nearest
    }

    // MARK: - 触摸

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let target = target(at: touch.location(in: self)) else { continue }
            begin(target, for: touch)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let newTarget = target(at: touch.location(in: self))
            let current = touchTargets[touch]
            guard newTarget != current else { continue }
            if let current { end(current, for: touch) }
            if let newTarget { begin(newTarget, for: touch) }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if let current = touchTargets[touch] { end(current, for: touch) }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { releaseAll() }
    }

    @objc private func handleResignActive() {
        releaseAll()
    }

    private func begin(_ target: Target, for touch: UITouch) {
        touchTargets[touch] = target
        let count = (pressCounts[target] ?? 0) + 1
        pressCounts[target] = count
        guard count == 1 else { return }
        emitDown(target)
    }

    private func emitDown(_ target: Target) {
        defer { if hapticsEnabled { Haptics.tap() } }
        switch target {
        case .left:
            activeDPad = .left
            setNeedsDisplay()
            onLeft?(true)
        case .right:
            activeDPad = .right
            setNeedsDisplay()
            onRight?(true)
        case .down:
            activeDPad = .down
            setNeedsDisplay()
            onDown?(true)
        case .up:
            // 掌机原版里上方向没有功能：按下只给视觉 / 触感反馈，不影响对局
            activeDPad = .up
            setNeedsDisplay()
        case .a:
            animatePress(aButton, pressed: true)
            onRotateCW?()
        case .b:
            animatePress(bButton, pressed: true)
            onRotateCCW?()
        }
    }

    private func end(_ target: Target, for touch: UITouch) {
        touchTargets[touch] = nil
        let count = max(0, (pressCounts[target] ?? 1) - 1)
        pressCounts[target] = count
        guard count == 0 else { return }
        emitUp(target)
    }

    private func emitUp(_ target: Target) {
        switch target {
        case .left:
            if activeDPad == .left { activeDPad = nil; setNeedsDisplay() }
            onLeft?(false)
        case .right:
            if activeDPad == .right { activeDPad = nil; setNeedsDisplay() }
            onRight?(false)
        case .down:
            if activeDPad == .down { activeDPad = nil; setNeedsDisplay() }
            onDown?(false)
        case .up:
            if activeDPad == .up { activeDPad = nil; setNeedsDisplay() }
        case .a:
            animatePress(aButton, pressed: false)
        case .b:
            animatePress(bButton, pressed: false)
        }
    }

    private func releaseAll() {
        let active = Set(touchTargets.values)
        guard !active.isEmpty else {
            activeDPad = nil
            return
        }
        touchTargets.removeAll()
        for target in active {
            pressCounts[target] = 0
            switch target {
            case .left: onLeft?(false)
            case .right: onRight?(false)
            case .down: onDown?(false)
            case .up: break
            case .a: animatePress(aButton, pressed: false)
            case .b: animatePress(bButton, pressed: false)
            }
        }
        activeDPad = nil
        setNeedsDisplay()
    }

    private func animatePress(_ button: UIView, pressed: Bool) {
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            button.transform = pressed ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity
            button.layer.shadowOpacity = pressed ? 0.06 : 0.14
        }
    }
}

#if DEBUG
extension ControlPadView {
    /// 仅用于自检：输出实际几何，便于确认圆钮尺寸与间距
    func debugDescribeGeometry() -> String {
        layoutIfNeeded()
        let aD = aRect.width
        let bD = bRect.width
        let aB = hypot(aCenter.x - bCenter.x, aCenter.y - bCenter.y) - (aD + bD) / 2
        let gapToPad = bRect.minX - padRect.maxX
        let adjacent = hypot(
            dPadButtons[0].center.x - dPadButtons[2].center.x,
            dPadButtons[0].center.y - dPadButtons[2].center.y
        ) - buttonDiameter
        return String(
            format: "pad=%.1fx%.1f button=%.1f offset=%.1f diagonalGap=%.1f A=%.1f B=%.1f A-B gap=%.1f B-pad gap=%.1f",
            padRect.width, padRect.height, buttonDiameter, buttonOffset, adjacent,
            aD, bD, aB, gapToPad
        )
    }

    /// 仅用于自检：验证落点分区
    func debugVerifyRegions() -> [String] {
        layoutIfNeeded()
        var report: [String] = []
        func expect(_ point: CGPoint, _ name: String) {
            let actual = target(at: point).map { String(describing: $0) } ?? "nil"
            report.append("\(name): \(actual == name ? "ok" : "FAIL(expected \(name), got \(actual))")")
        }
        func center(_ target: Target) -> CGPoint {
            dPadButtons.first { $0.target == target }?.center ?? .zero
        }
        expect(center(.left), "left")
        expect(center(.right), "right")
        expect(center(.down), "down")
        expect(center(.up), "up")
        // 中心孔附近按最近的圆钮判定，不能是死区
        expect(CGPoint(x: padCenter.x - 18, y: padCenter.y), "left")
        expect(CGPoint(x: padCenter.x + 18, y: padCenter.y), "right")
        expect(CGPoint(x: padCenter.x, y: padCenter.y + 18), "down")
        expect(CGPoint(x: padCenter.x, y: padCenter.y - 18), "up")
        // 包围盒四角不抢触摸
        expect(CGPoint(x: padRect.minX + 3, y: padRect.minY + 3), "nil")
        expect(CGPoint(x: padRect.maxX - 3, y: padRect.maxY - 3), "nil")
        expect(aCenter, "a")
        expect(bCenter, "b")
        return report
    }

    /// 仅用于自检：验证按下 / 抬起会正确派发回调
    func debugVerifyDispatch() -> [String] {
        var events: [String] = []
        onLeft = { events.append("left:\($0)") }
        onRight = { events.append("right:\($0)") }
        onDown = { events.append("down:\($0)") }
        onRotateCW = { events.append("cw") }
        onRotateCCW = { events.append("ccw") }

        emitDown(.left)
        emitUp(.left)
        emitDown(.down)
        emitUp(.down)
        emitDown(.up)
        emitUp(.up)
        emitDown(.a)
        emitUp(.a)
        emitDown(.b)
        emitUp(.b)
        return events
    }
}
#endif

struct ControlsView: View {
    let model: GameViewModel

    var body: some View {
        ControlPad(
            consoleColor: model.consoleColor,
            hapticsEnabled: model.hapticsEnabled,
            onLeft: { pressed in
                if pressed { model.pressLeft() } else { model.releaseLeft() }
            },
            onRight: { pressed in
                if pressed { model.pressRight() } else { model.releaseRight() }
            },
            onDown: { pressed in
                model.setSoftDrop(pressed)
            },
            onRotateCW: { model.rotateCW() },
            onRotateCCW: { model.rotateCCW() }
        )
    }
}
