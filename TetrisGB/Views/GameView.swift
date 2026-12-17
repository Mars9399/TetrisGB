import SwiftUI

struct GameView: View {
    @ObservedObject var model: GameViewModel

    private var render: RenderState { model.render }
    private var consoleColor: ConsoleColor { model.consoleColor }

    /// 右侧信息栏宽度
    private let railWidth: CGFloat = 88
    /// 左右留白
    private let hPad: CGFloat = 18
    private let topPad: CGFloat = 14
    private let gap: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let metrics = Metrics(
                size: geo.size,
                hPad: hPad,
                topPad: topPad,
                gap: gap,
                railWidth: railWidth,
                columns: render.columns,
                rows: render.rows
            )

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                // MARK: 屏幕区
                screenSection(metrics: metrics)
                    .padding(.horizontal, hPad)
                    .padding(.top, topPad)

                // MARK: 控制区
                ControlsView(model: model)
                    .frame(height: metrics.controlsH)
                    .padding(.top, 10)
                    .padding(.horizontal, hPad)

                // MARK: 底部线稿装饰
                BrickGameDecal(strokeColor: consoleColor.decal)
                    .frame(height: metrics.decalH)
                    .padding(.horizontal, hPad)
                    .padding(.top, 4)
                    .padding(.bottom, 10)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay { stateOverlay }
        .animation(.easeOut(duration: 0.22), value: model.isPaused)
        .animation(.easeOut(duration: 0.22), value: render.phase)
    }

    // MARK: - 屏幕区（棋盘 + 右侧信息栏）

    private func screenSection(metrics: Metrics) -> some View {
        HStack(alignment: .center, spacing: gap) {
            boardSection(width: metrics.boardW, height: metrics.boardH)
            sideRail
                .frame(width: railWidth, height: max(344, metrics.boardH))
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(consoleColor.screenBezel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(consoleColor.buttonEdge, lineWidth: 1.5)
        )
        .shadow(color: Color.black.opacity(0.25), radius: 18, x: 0, y: 10)
    }

    // MARK: - 尺寸

    struct Metrics {
        let boardW: CGFloat
        let boardH: CGFloat
        let controlsH: CGFloat
        let decalH: CGFloat

        init(size: CGSize, hPad: CGFloat, topPad: CGFloat, gap: CGFloat, railWidth: CGFloat, columns: Int, rows: Int) {
            let ratio = CGFloat(columns) / CGFloat(max(rows, 1))
            let ctrlWidth = size.width - hPad * 2
            // 宽而矮的场地仍要为信息栏留足高度，小屏先缩减底部装饰。
            let padFootprint = min(ctrlWidth * 0.52, size.height * 0.28)
            let controlsH = padFootprint + 22
            let maxW = size.width - hPad * 2 - gap * 2 - railWidth - 20
            let available = size.height - topPad - controlsH - 50
            let decalH = min(110, max(0, available - 344))
            let maxH = available - decalH
            // BoardView 四周各有 9pt 内边距，内部网格保持正方形。
            let innerWidth = max(0, min(maxW - 18, (maxH - 18) * ratio))
            boardW = innerWidth + 18
            boardH = innerWidth / ratio + 18
            self.controlsH = controlsH
            self.decalH = decalH
        }
    }

    // MARK: - 棋盘

    private func boardSection(width: CGFloat, height: CGFloat) -> some View {
        BoardView(render: render, skin: model.skin)
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .onTapGesture { model.rotateCW() }
            .gesture(swipeGesture)
    }

    // MARK: - 右侧信息栏（NEXT / 消除提示 / 分数 / 行数 / 等级）

    private var sideRail: some View {
        VStack(spacing: 0) {
            topRow
            Spacer(minLength: 6)
            nextCard
            Spacer(minLength: 6)
            toastSlot
            Spacer(minLength: 6)
            statsCard
            Spacer(minLength: 6)
        }
    }

    private var topRow: some View {
        HStack(spacing: 4) {
            Text(model.modeTitle)
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(consoleColor.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.45)))

            Spacer(minLength: 0)

            Button {
                model.togglePause()
            } label: {
                Image(systemName: "pause.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(consoleColor.inkSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.white.opacity(0.55)))
                    .overlay(Circle().strokeBorder(consoleColor.buttonEdge, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .frame(height: 26)
    }

    private var nextCard: some View {
        VStack(spacing: 3) {
            railLabel("NEXT")
            NextPieceView(kind: render.nextKind, skin: model.skin)
                .frame(width: 60, height: 44)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(cardBackground)
        .overlay(cardBorder)
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                railLabel("SCORE")
                Text(String(format: "%06d", render.score))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(consoleColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.18), value: render.score)
            }

            Rectangle()
                .fill(consoleColor.buttonEdge)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 2) {
                railLabel("BEST")
                Text(String(format: "%06d", max(render.score, model.currentBest)))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(consoleColor.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Rectangle()
                .fill(consoleColor.buttonEdge)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 3) {
                railLabel("LINES")
                Text("\(render.lines)/\(render.target)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(consoleColor.inkSecondary)
                ProgressBar(value: Double(render.lines) / Double(max(render.target, 1)))
                    .frame(height: 3)
            }

            VStack(alignment: .leading, spacing: 2) {
                railLabel("LEVEL")
                Text("\(render.level)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xE65100))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(cardBackground)
        .overlay(cardBorder)
    }

    private func railLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .bold, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(consoleColor.inkTertiary)
            .lineLimit(1)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(consoleColor.cardBackground)
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
    }

    /// 消除得分提示：固定高度占位，夹在 NEXT 和 SCORE 之间，不遮棋盘
    private var toastSlot: some View {
        ZStack {
            if let toast = model.toast {
                VStack(spacing: 0) {
                    Text(toast.title)
                        .font(.system(size: 10.5, weight: .black, design: .rounded))
                        .tracking(0.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("+\(toast.points)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .opacity(0.9)
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(hex: 0x3B2E16).opacity(0.88))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                )
                .transition(.scale(scale: 0.82).combined(with: .opacity))
            }
        }
        .frame(height: 36)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: model.toast)
    }

    // MARK: - 手势

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                guard render.phase == .playing, !model.isPaused else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dx) > abs(dy) {
                    if dx > 22 { model.pressRight(); model.releaseRight() }
                    else if dx < -22 { model.pressLeft(); model.releaseLeft() }
                } else if dy > 26 {
                    model.setSoftDrop(true)
                }
            }
            .onEnded { _ in
                model.setSoftDrop(false)
            }
    }

    // MARK: - 覆盖层

    @ViewBuilder
    private var stateOverlay: some View {
        if model.isPaused {
            OverlayCard(consoleColor: consoleColor) {
                PausePanel(model: model)
            }
        } else if render.phase == .gameOver {
            OverlayCard(consoleColor: consoleColor) {
                GameOverPanel(model: model, render: render)
            }
        } else if render.phase == .won {
            OverlayCard(consoleColor: consoleColor) {
                WinPanel(model: model, render: render)
            }
        }
    }
}

struct ProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xF9A825).opacity(0.85), Color(hex: 0xF57F17)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
    }
}
