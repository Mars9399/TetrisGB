import SwiftUI

struct MenuView: View {
    @ObservedObject var model: GameViewModel

    @State private var mode: GameMode = .a
    @State private var showingStages = false
    @State private var level = 0
    @State private var height = 0

    private var consoleColor: ConsoleColor { model.consoleColor }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                content
                    .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)

            // MARK: 掌机屏幕标题区
            titleScreen
                .padding(.horizontal, 18)

            // MARK: 模式与设置
            VStack(spacing: 12) {
                challengeMenu
                modeCards
                VStack(spacing: 10) {
                    PillPicker(
                        title: "START LEVEL",
                        values: Array(0...9),
                        selection: $level,
                        accentColor: consoleColor.ink
                    )
                    if mode == .b {
                        PillPicker(
                            title: "GARBAGE HEIGHT",
                            values: Array(0...5),
                            selection: $height,
                            accentColor: consoleColor.ink
                        )
                    }
                    fieldRow
                    colorRow
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(consoleColor.cardBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
                )

                startButton
            }
            .padding(.top, 18)
            .padding(.horizontal, 18)

            settingsRow
                .padding(.top, 14)
                .padding(.horizontal, 18)

            // MARK: 底部线稿装饰
            BrickGameDecal(strokeColor: consoleColor.decal)
                .frame(height: 110)
                .padding(.top, 8)
                .padding(.horizontal, 18)
                .padding(.bottom, 10)

            Spacer(minLength: 6)

            Text("TETRIS GB · v1.2 · BRICK GAME STYLE")
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(consoleColor.inkTertiary.opacity(0.8))
                .padding(.bottom, 14)
        }
        .padding(.bottom, 18)
    }

    // MARK: - 掌机屏幕标题区

    private var titleScreen: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Text("BRICK GAME")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(Color.white.opacity(0.8))

                Text("TETRIS")
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .tracking(6)
                    .foregroundStyle(Color.white)

                Text(model.fieldSize.isStandard
                     ? "10 × 18 掌机原版 · 30 级重力表"
                     : "\(model.fieldSize.label) 自定义场地 · 30 级重力表")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.75))
            }
            .padding(.vertical, 22)

            // 模拟掌机屏幕里的小装饰：方块图案
            HStack(spacing: 6) {
                ForEach([PieceKind.i, .o, .t, .s, .z], id: \.self) { kind in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Palette.piece(kind, skin: model.skin))
                        .frame(width: 18, height: 18)
                }
            }
            .opacity(0.9)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    model.skin == .dmg
                    ? Color(hex: 0x9BBC0F)
                    : Color(hex: 0x16181D)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(consoleColor.screenBezel, lineWidth: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(consoleColor.buttonEdge, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 8)
    }

    // MARK: - 场地尺寸

    private var fieldRow: some View {
        HStack {
            Picker("列数", selection: $model.fieldColumns) {
                ForEach(FieldSize.columnChoices, id: \.self) { Text("\($0) 列").tag($0) }
            }
            Spacer()
            Picker("行数", selection: $model.fieldRows) {
                ForEach(FieldSize.rowChoices, id: \.self) { Text("\($0) 行").tag($0) }
            }
            Spacer()
            Button("标准") {
                model.fieldColumns = FieldSize.standard.columns
                model.fieldRows = FieldSize.standard.rows
            }
            .disabled(model.fieldSize.isStandard)
        }
        .pickerStyle(.menu)
        .font(.subheadline.bold())
        .tint(consoleColor.ink)
    }

    private var challengeMenu: some View {
        DisclosureGroup(isExpanded: $showingStages) {
            VStack(spacing: 6) {
                ForEach(Challenge.stages) { stage in
                    let locked = stage.id > model.completed + 1
                    let best = UserDefaults.standard.integer(forKey: stage.recordKey)
                    Button {
                        model.play(stage)
                    } label: {
                        HStack {
                            Image(systemName: locked ? "lock.fill" : stage.id <= model.completed ? "checkmark.circle.fill" : "play.fill")
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(stage.id)  \(stage.name)").font(.subheadline.bold())
                                Text("LV \(stage.speed) · 消除 \(stage.goal) 行 · 底层 \(stage.gaps.count) 行")
                                    .font(.caption)
                            }
                            Spacer()
                            if best > 0 { Text("最佳 \(best)").font(.caption.monospacedDigit()) }
                        }
                        .padding(10)
                        .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(locked)
                    .opacity(locked ? 0.55 : 1)
                }
            }
        } label: {
            HStack {
                Label("闯关", systemImage: "flag.checkered").font(.headline)
                Text("10 × 18").font(.caption.monospacedDigit())
                Spacer()
                Text("\(model.completed) / \(Challenge.stages.count)").font(.subheadline.bold())
            }
        }
        .foregroundStyle(consoleColor.ink)
        .tint(consoleColor.ink)
        .padding(14)
        .background(consoleColor.cardBackground, in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - 壳体颜色

    private var colorRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("主机颜色")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(consoleColor.inkTertiary)
                Spacer()
                Text(model.consoleColor.label)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(consoleColor.inkSecondary)
            }

            HStack(spacing: 8) {
                ForEach(ConsoleColor.allCases, id: \.self) { color in
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            model.consoleColor = color
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(color.shell)
                                .frame(width: 34, height: 34)
                            Circle()
                                .strokeBorder(
                                    model.consoleColor == color
                                    ? consoleColor.ink
                                    : Color.white.opacity(0.6),
                                    lineWidth: model.consoleColor == color ? 2.5 : 1
                                )
                                .frame(width: 34, height: 34)
                            if model.consoleColor == color {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(color == .yellow || color == .mint || color == .orange ? consoleColor.ink : Color.white)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var modeCards: some View {
        HStack(spacing: 10) {
            ModeCard(
                mode: .a,
                subtitle: GameMode.a.goalText,
                best: model.bestA,
                selected: mode == .a,
                consoleColor: consoleColor
            ) { mode = .a }
            ModeCard(
                mode: .b,
                subtitle: GameMode.b.goalText,
                best: model.bestB,
                selected: mode == .b,
                consoleColor: consoleColor
            ) { mode = .b }
        }
    }

    private var startButton: some View {
        Button {
            // 切屏动画期间连点会开出两局；screen 已切走就忽略后续点击
            guard model.screen == .menu else { return }
            model.startGame(mode: mode, level: level, height: mode == .b ? height : 0)
        } label: {
            HStack(spacing: 10) {
                Text("START")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .tracking(2.4)
                Text(mode == .a
                     ? "LV \(level) · \(model.fieldSize.label)"
                     : "LV \(level) · H\(height) · \(model.fieldSize.label)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .opacity(0.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x5B76F0), Color(hex: 0x3B51D2)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var settingsRow: some View {
        HStack(spacing: 7) {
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

            ToggleChip(
                icon: "square.dashed",
                title: "落点",
                isOn: model.ghostEnabled,
                accentColor: consoleColor.ink
            ) { model.ghostEnabled.toggle() }

            ToggleChip(
                icon: "circle.lefthalf.filled",
                title: model.skin == .modern ? "彩色" : "绿色",
                isOn: model.skin == .dmg,
                accentColor: consoleColor.ink
            ) { model.skin = model.skin == .modern ? .dmg : .modern }
        }
    }
}

private struct ModeCard: View {
    let mode: GameMode
    let subtitle: String
    let best: Int
    let selected: Bool
    let consoleColor: ConsoleColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(mode.rawValue)
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(selected ? consoleColor.ink : consoleColor.inkSecondary)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(consoleColor.inkTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Text("BEST")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(consoleColor.inkTertiary)
                    Text(best > 0 ? String(format: "%06d", best) : "------")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(consoleColor.inkSecondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 118)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(selected ? consoleColor.cardBackground : consoleColor.cardBackground.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? consoleColor.ink.opacity(0.55) : Color.white.opacity(0.45), lineWidth: selected ? 1.6 : 1)
            )
            .shadow(color: Color.black.opacity(selected ? 0.08 : 0.04), radius: selected ? 10 : 3, x: 0, y: selected ? 5 : 1)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

struct PillPicker: View {
    let title: String
    let values: [Int]
    @Binding var selection: Int
    var pillHeight: CGFloat = 42
    var showValue: Bool = true
    var accentColor: Color = Palette.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(Color(hex: 0x6B5D3F))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if showValue {
                    Text("\(selection)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentColor.opacity(0.8))
                }
            }
            HStack(spacing: 5) {
                ForEach(values, id: \.self) { value in
                    Button {
                        selection = value
                    } label: {
                        Text("\(value)")
                            .font(.system(size: pillHeight > 40 ? 13 : 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(value == selection ? Color.white : accentColor.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .frame(height: pillHeight)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(value == selection ? accentColor : Color.white.opacity(0.55))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(value == selection ? Color.clear : Color.white.opacity(0.5), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ToggleChip: View {
    let icon: String
    let title: String
    let isOn: Bool
    var accentColor: Color = Palette.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isOn ? Color.white : accentColor.opacity(0.8))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isOn ? accentColor : Color.white.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isOn ? Color.clear : Color.white.opacity(0.5), lineWidth: 1)
            )
        }
        .buttonStyle(PressableButtonStyle())
    }
}
