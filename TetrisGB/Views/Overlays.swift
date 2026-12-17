import SwiftUI

struct OverlayCard<Content: View>: View {
    let consoleColor: ConsoleColor
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
            content
                .padding(24)
                .frame(maxWidth: 330)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(consoleColor.overlayBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.22), radius: 34, x: 0, y: 18)
                .padding(.horizontal, 28)
        }
        .transition(.opacity)
    }
}

struct ActionButton: View {
    enum Style { case filled, outlined, plain }

    let title: String
    var style: Style = .filled
    let consoleColor: ConsoleColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .foregroundStyle(
                    style == .filled
                    ? Color.white
                    : (style == .outlined ? consoleColor.ink : consoleColor.inkSecondary)
                )
                .background {
                    if style == .filled {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(LinearGradient(colors: [Color(hex: 0x5B76F0), Color(hex: 0x3F58D8)], startPoint: .top, endPoint: .bottom))
                    } else if style == .outlined {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(consoleColor.cardBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(consoleColor.ink.opacity(0.14), lineWidth: 1)
                            )
                    }
                }
        }
        .buttonStyle(PressableButtonStyle())
    }
}

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct StatLine: View {
    let title: String
    let value: String
    let consoleColor: ConsoleColor

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.3)
                .foregroundStyle(consoleColor.inkTertiary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(consoleColor.ink)
        }
    }
}

struct PausePanel: View {
    @ObservedObject var model: GameViewModel

    private var consoleColor: ConsoleColor { model.consoleColor }

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("PAUSED")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .tracking(3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(consoleColor.ink)
                Text(model.challenge?.name ?? model.modeTitle)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(consoleColor.inkTertiary)
            }
            VStack(spacing: 8) {
                StatLine(title: "SCORE", value: String(format: "%06d", model.render.score), consoleColor: consoleColor)
                StatLine(title: "LINES", value: "\(model.render.lines) / \(model.render.target)", consoleColor: consoleColor)
                StatLine(title: "LEVEL", value: "\(model.render.level)", consoleColor: consoleColor)
            }
            .padding(.vertical, 4)

            HStack(spacing: 8) {
                ToggleChip(
                    icon: model.musicEnabled ? "music.note" : "music.note.slash",
                    title: "音乐",
                    isOn: model.musicEnabled,
                    accentColor: consoleColor.ink
                ) { model.musicEnabled.toggle() }

                ToggleChip(
                    icon: model.sfxEnabled ? "waveform" : "waveform.slash",
                    title: "音效",
                    isOn: model.sfxEnabled,
                    accentColor: consoleColor.ink
                ) { model.sfxEnabled.toggle() }
                ToggleChip(icon: "iphone.radiowaves.left.and.right", title: "振动",
                           isOn: model.hapticsEnabled, accentColor: consoleColor.ink) {
                    model.hapticsEnabled.toggle()
                }
            }

            VStack(spacing: 9) {
                ActionButton(title: "继续游戏", consoleColor: consoleColor) { model.togglePause() }
                ActionButton(title: "重新开始", style: .outlined, consoleColor: consoleColor) { model.restart() }
                ActionButton(title: "返回主菜单", style: .plain, consoleColor: consoleColor) { model.exitToMenu() }
            }
        }
    }
}

struct GameOverPanel: View {
    @ObservedObject var model: GameViewModel
    let render: RenderState

    private var consoleColor: ConsoleColor { model.consoleColor }

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("GAME OVER")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .tracking(2.4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(consoleColor.ink)
                Text("堆到顶了")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(consoleColor.inkTertiary)
            }
            Text(String(format: "%06d", render.score))
                .font(.system(size: 38, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(consoleColor.ink)
            VStack(spacing: 8) {
                StatLine(title: "LINES", value: "\(render.lines)", consoleColor: consoleColor)
                StatLine(title: "LEVEL", value: "\(render.level)", consoleColor: consoleColor)
                StatLine(title: "BEST", value: String(format: "%06d", model.currentBest), consoleColor: consoleColor)
            }
            VStack(spacing: 9) {
                ActionButton(title: "再来一局", consoleColor: consoleColor) { model.restart() }
                ActionButton(title: "返回主菜单", style: .plain, consoleColor: consoleColor) { model.exitToMenu() }
            }
        }
    }
}

struct WinPanel: View {
    @ObservedObject var model: GameViewModel
    let render: RenderState

    private var consoleColor: ConsoleColor { model.consoleColor }

    @State private var launched = false

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color(hex: 0xF9A825).opacity(0.15))
                    .frame(width: 78, height: 78)
                PixelRocket()
                    .frame(width: 30, height: 40)
                    .offset(y: launched ? -30 : 14)
                    .opacity(launched ? 0 : 1)
            }
            .frame(height: 78)
            .clipped()
            .onAppear {
                withAnimation(.easeIn(duration: 1.6).repeatForever(autoreverses: false)) {
                    launched = true
                }
            }

            VStack(spacing: 4) {
                Text(model.challenge.map { $0.next == nil ? "全部关卡完成" : $0.name + " · 通关" } ?? (render.mode == .a ? "ROCKET LAUNCH" : "B-TYPE CLEAR"))
                    .font(.system(size: 19, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(consoleColor.ink)
                Text("\(render.target) 行达成")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(consoleColor.inkTertiary)
            }

            Text(String(format: "%06d", render.score))
                .font(.system(size: 38, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(consoleColor.ink)

            VStack(spacing: 8) {
                StatLine(title: "LINES", value: "\(render.lines)", consoleColor: consoleColor)
                StatLine(title: "LEVEL", value: "\(render.level)", consoleColor: consoleColor)
                StatLine(title: "BEST", value: String(format: "%06d", model.currentBest), consoleColor: consoleColor)
            }

            VStack(spacing: 9) {
                if render.phase == .won, let next = model.challenge?.next {
                    ActionButton(title: "下一关 · " + next.name, consoleColor: consoleColor) { model.play(next) }
                } else {
                    ActionButton(title: "再来一局", consoleColor: consoleColor) { model.restart() }
                }
                ActionButton(title: "返回主菜单", style: .plain, consoleColor: consoleColor) { model.exitToMenu() }
            }
        }
    }
}

/// 像素火箭：A-TYPE 通关时升空
struct PixelRocket: View {
    private let shell = Color(hex: 0xE6EAF2)
    private let port = Color(hex: 0x5B9DFF)
    private let accent = Color(hex: 0xFB7185)
    private let flame = Color(hex: 0xFBBF24)

    var body: some View {
        Canvas { context, size in
            let cols: CGFloat = 7
            let rows: CGFloat = 8
            let cell = min(size.width / cols, size.height / rows)
            let originX = (size.width - cell * cols) / 2
            let originY = (size.height - cell * rows) / 2

            let pixels: [(Int, Int, Color)] = [
                (3, 0, accent),
                (2, 1, accent), (3, 1, shell), (4, 1, shell),
                (2, 2, shell), (3, 2, port), (4, 2, shell),
                (2, 3, shell), (3, 3, port), (4, 3, shell),
                (2, 4, shell), (3, 4, shell), (4, 4, shell),
                (1, 5, accent), (2, 5, shell), (3, 5, shell), (4, 5, shell), (5, 5, accent),
                (1, 6, accent), (2, 6, shell), (3, 6, flame), (4, 6, shell), (5, 6, accent),
                (3, 7, flame)
            ]

            for (col, row, color) in pixels {
                let rect = CGRect(
                    x: originX + CGFloat(col) * cell,
                    y: originY + CGFloat(row) * cell,
                    width: cell * 0.92,
                    height: cell * 0.92
                )
                context.fill(Path(rect), with: .color(color))
            }
        }
    }
}
