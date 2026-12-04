import SwiftUI

struct RootView: View {
    @StateObject private var model = GameViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            consoleShell
            Group {
                switch model.screen {
                case .menu:
                    MenuView(model: model)
                case .game:
                    GameView(model: model)
                }
            }
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.24), value: model.screen)
        .onChange(of: scenePhase) { _, newPhase in
            model.handleScenePhase(newPhase)
        }
        .onAppear {
            // 启动即后台预渲染音乐 / 音效 PCM，避免开局首帧在主线程合成
            Chiptune.shared.prewarm()
            model.handleLaunchArguments()
        }
        .statusBarHidden(true)
        .preferredColorScheme(.light)
        .ignoresSafeArea()
    }

    /// 掌机壳体背景：纯色 + 顶部/底部柔和阴影弧线
    private var consoleShell: some View {
        GeometryReader { geo in
            let color = model.consoleColor
            ZStack {
                color.shell
                    .ignoresSafeArea()

                // 顶部内凹弧线，模拟掌机上半部分
                VStack {
                    color.shellDark
                        .frame(height: geo.size.height * 0.12)
                        .mask(
                            Ellipse()
                                .scale(x: 1.4, y: 1.0, anchor: .top)
                                .offset(y: -geo.size.height * 0.06)
                        )
                        .opacity(0.35)
                    Spacer()
                }

                // 底部柔和阴影，增加厚度感
                VStack {
                    Spacer()
                    color.shellDark
                        .frame(height: geo.size.height * 0.08)
                        .mask(
                            Ellipse()
                                .scale(x: 1.3, y: 1.0, anchor: .bottom)
                                .offset(y: geo.size.height * 0.04)
                        )
                        .opacity(0.40)
                }
            }
        }
    }
}

#Preview {
    RootView()
}
