import SwiftUI

/// 复古 Brick Game 掌机下方的装饰线稿：举着游戏机的小孩 + BRICK GAME 字样。
/// 背景透明，描边颜色跟随掌机壳颜色自动反色。
struct BrickGameDecal: View {
    var strokeColor: Color = Color.black.opacity(0.35)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 260, size.height / 180)
            let origin = CGPoint(
                x: size.width / 2 - 130 * scale,
                y: size.height / 2 - 90 * scale
            )
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
            }

            let stroke = strokeColor
            let lineWidth = max(1.2, 1.8 * scale)

            // MARK: 小孩头部（圆形）
            let headCenter = pt(130, 58)
            let headRadius = 26 * scale
            var head = Path()
            head.addEllipse(in: CGRect(
                x: headCenter.x - headRadius,
                y: headCenter.y - headRadius,
                width: headRadius * 2,
                height: headRadius * 2
            ))
            context.stroke(head, with: .color(stroke), lineWidth: lineWidth)

            // 头发（刘海弧线）
            var hair = Path()
            hair.move(to: pt(108, 48))
            hair.addQuadCurve(to: pt(152, 48), control: pt(130, 32))
            hair.addQuadCurve(to: pt(130, 40), control: pt(145, 42))
            hair.addQuadCurve(to: pt(108, 48), control: pt(115, 42))
            context.fill(hair, with: .color(stroke.opacity(0.18)))
            context.stroke(hair, with: .color(stroke), lineWidth: lineWidth)

            // 眼睛（两个小圆点）
            let eyeR = 2.2 * scale
            for dx in [-8.0, 8.0] {
                var eye = Path()
                eye.addEllipse(in: CGRect(
                    x: headCenter.x + dx * scale - eyeR,
                    y: headCenter.y - 2 * scale - eyeR,
                    width: eyeR * 2,
                    height: eyeR * 2
                ))
                context.fill(eye, with: .color(stroke))
            }

            // 微笑
            var smile = Path()
            smile.move(to: pt(122, 68))
            smile.addQuadCurve(to: pt(138, 68), control: pt(130, 76))
            context.stroke(smile, with: .color(stroke), lineWidth: lineWidth)

            // MARK: 游戏机（举在胸前）
            let consoleRect = CGRect(
                x: pt(90, 82).x,
                y: pt(90, 82).y,
                width: 80 * scale,
                height: 58 * scale
            )
            let console = Path(roundedRect: consoleRect, cornerRadius: 6 * scale, style: .continuous)
            context.stroke(console, with: .color(stroke), lineWidth: lineWidth)

            // 游戏机屏幕
            let screenRect = CGRect(
                x: consoleRect.minX + 10 * scale,
                y: consoleRect.minY + 8 * scale,
                width: 44 * scale,
                height: 32 * scale
            )
            let screen = Path(roundedRect: screenRect, cornerRadius: 3 * scale, style: .continuous)
            context.stroke(screen, with: .color(stroke), lineWidth: lineWidth)

            // 屏幕里的俄罗斯方块图案（三个小方块）
            let block = 5.5 * scale
            let blocks: [(CGFloat, CGFloat)] = [(2, 14), (8, 14), (14, 14), (2, 8), (8, 8)]
            for (bx, by) in blocks {
                let rect = CGRect(
                    x: screenRect.minX + bx * scale,
                    y: screenRect.minY + by * scale,
                    width: block,
                    height: block
                )
                context.fill(Path(rect), with: .color(stroke.opacity(0.35)))
            }

            // 游戏机右侧按钮
            let btnR = 4.5 * scale
            for by in [16.0, 32.0] {
                var btn = Path()
                btn.addEllipse(in: CGRect(
                    x: consoleRect.maxX - 18 * scale - btnR,
                    y: consoleRect.minY + by * scale - btnR,
                    width: btnR * 2,
                    height: btnR * 2
                ))
                context.stroke(btn, with: .color(stroke), lineWidth: lineWidth)
            }

            // 游戏机底部方向键（十字）
            let dpadCenter = CGPoint(
                x: consoleRect.minX + 32 * scale,
                y: consoleRect.maxY - 10 * scale
            )
            let dpadArm = 7 * scale
            let dpadW = 3 * scale
            var dpad = Path()
            dpad.move(to: CGPoint(x: dpadCenter.x - dpadW, y: dpadCenter.y - dpadArm))
            dpad.addLine(to: CGPoint(x: dpadCenter.x + dpadW, y: dpadCenter.y - dpadArm))
            dpad.addLine(to: CGPoint(x: dpadCenter.x + dpadW, y: dpadCenter.y - dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x + dpadArm, y: dpadCenter.y - dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x + dpadArm, y: dpadCenter.y + dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x + dpadW, y: dpadCenter.y + dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x + dpadW, y: dpadCenter.y + dpadArm))
            dpad.addLine(to: CGPoint(x: dpadCenter.x - dpadW, y: dpadCenter.y + dpadArm))
            dpad.addLine(to: CGPoint(x: dpadCenter.x - dpadW, y: dpadCenter.y + dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x - dpadArm, y: dpadCenter.y + dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x - dpadArm, y: dpadCenter.y - dpadW))
            dpad.addLine(to: CGPoint(x: dpadCenter.x - dpadW, y: dpadCenter.y - dpadW))
            dpad.closeSubpath()
            context.stroke(dpad, with: .color(stroke), lineWidth: lineWidth)

            // 手臂（左右两条弧线，从头部两侧伸到游戏机）
            var leftArm = Path()
            leftArm.move(to: pt(108, 78))
            leftArm.addQuadCurve(to: pt(92, 95), control: pt(96, 84))
            context.stroke(leftArm, with: .color(stroke), lineWidth: lineWidth)

            var rightArm = Path()
            rightArm.move(to: pt(152, 78))
            rightArm.addQuadCurve(to: pt(168, 95), control: pt(164, 84))
            context.stroke(rightArm, with: .color(stroke), lineWidth: lineWidth)

            // MARK: BRICK GAME 字样
            drawText(
                context: &context,
                text: "BRICK GAME",
                at: pt(130, 155),
                scale: scale,
                color: stroke
            )
        }
    }

    // 用最简像素字体拼出 BRICK GAME（避免自定义字体依赖）
    private func drawText(
        context: inout GraphicsContext,
        text: String,
        at center: CGPoint,
        scale: CGFloat,
        color: Color
    ) {
        let letters: [Character: [(CGFloat, CGFloat)]] = [
            "B": [(0,0),(1,0),(2,0),(0,1),(2,1),(0,2),(1,2),(2,2),(0,3),(2,3),(0,4),(1,4),(2,4)],
            "R": [(0,0),(1,0),(2,0),(0,1),(2,1),(0,2),(1,2),(2,2),(0,3),(1,3),(0,4),(2,4)],
            "I": [(0,0),(0,1),(0,2),(0,3),(0,4)],
            "C": [(1,0),(2,0),(0,1),(0,2),(0,3),(1,4),(2,4)],
            "K": [(0,0),(0,1),(0,2),(0,3),(0,4),(1,2),(2,1),(2,3),(3,0),(3,4)],
            "G": [(1,0),(2,0),(0,1),(3,1),(0,2),(2,2),(3,2),(0,3),(1,3),(2,3),(3,3),(1,4),(2,4)],
            "A": [(1,0),(0,1),(2,1),(0,2),(1,2),(2,2),(0,3),(2,3),(0,4),(2,4)],
            "M": [(0,0),(4,0),(0,1),(1,1),(3,1),(4,1),(0,2),(2,2),(4,2),(0,3),(4,3),(0,4),(4,4)],
            "E": [(0,0),(1,0),(2,0),(0,1),(0,2),(1,2),(2,2),(0,3),(0,4),(1,4),(2,4)],
            " ": []
        ]

        let pixel = 3.0 * scale
        let letterWidth: CGFloat = 5 * pixel
        let spacing = 1.5 * pixel
        let totalWidth = CGFloat(text.count) * (letterWidth + spacing) - spacing
        var x = center.x - totalWidth / 2
        let y = center.y - 2.5 * pixel

        for char in text {
            if let pixels = letters[char] {
                for (px, py) in pixels {
                    let rect = CGRect(
                        x: x + CGFloat(px) * pixel,
                        y: y + CGFloat(py) * pixel,
                        width: pixel,
                        height: pixel
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
            x += letterWidth + spacing
        }
    }
}

#Preview {
    ZStack {
        Color.yellow.opacity(0.9)
        BrickGameDecal(strokeColor: Color.brown.opacity(0.5))
            .frame(width: 280, height: 180)
    }
}
