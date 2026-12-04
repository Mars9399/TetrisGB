import SwiftUI

struct BoardView: View {
    let render: RenderState
    let skin: Skin

    private let inset: CGFloat = 9

    var body: some View {
        Canvas { context, size in
            draw(context: &context, size: size)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Palette.screen(skin))
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 18, x: 0, y: 10)
        .shadow(color: Color.black.opacity(0.06), radius: 3, x: 0, y: 1)
    }

    private func draw(context: inout GraphicsContext, size: CGSize) {
        let columns = render.columns
        let rows = render.rows
        let areaWidth = size.width - inset * 2
        let areaHeight = size.height - inset * 2
        let cell = min(areaWidth / CGFloat(columns), areaHeight / CGFloat(rows))
        let boardWidth = cell * CGFloat(columns)
        let boardHeight = cell * CGFloat(rows)
        let originX = (size.width - boardWidth) / 2
        let originY = (size.height - boardHeight) / 2

        // 屏幕内的凹陷井位
        let wellRect = CGRect(x: originX, y: originY, width: boardWidth, height: boardHeight)
        context.fill(
            Path(roundedRect: wellRect.insetBy(dx: -2, dy: -2), cornerRadius: 6, style: .continuous),
            with: .color(Palette.emptyWell(skin))
        )

        // 网格
        if skin == .modern {
            var grid = Path()
            for col in 1..<columns {
                let x = originX + CGFloat(col) * cell
                grid.move(to: CGPoint(x: x, y: originY))
                grid.addLine(to: CGPoint(x: x, y: originY + boardHeight))
            }
            for row in 1..<rows {
                let y = originY + CGFloat(row) * cell
                grid.move(to: CGPoint(x: originX, y: y))
                grid.addLine(to: CGPoint(x: originX + boardWidth, y: y))
            }
            context.stroke(grid, with: .color(Palette.grid(skin)), lineWidth: 1)
        }

        // 已固定的方块
        for row in 0..<rows {
            for col in 0..<columns {
                let value = render.cells[row * columns + col]
                guard value != 0 else { continue }
                if render.clearingRows.contains(row) && !render.flashOn { continue }
                let kind = PieceKind(rawValue: Int(value) - 1) ?? .t
                let rect = CGRect(
                    x: originX + CGFloat(col) * cell,
                    y: originY + CGFloat(row) * cell,
                    width: cell,
                    height: cell
                )
                drawBlock(in: &context, rect: rect, cell: cell, kind: kind)
            }
        }

        // 幽灵落点
        if !render.ghostCells.isEmpty {
            for point in render.ghostCells {
                let rect = CGRect(
                    x: originX + CGFloat(point.x) * cell,
                    y: originY + CGFloat(point.y) * cell,
                    width: cell,
                    height: cell
                )
                let path = Path(roundedRect: rect.insetBy(dx: cell * 0.1, dy: cell * 0.1), cornerRadius: cell * 0.2, style: .continuous)
                context.stroke(path, with: .color(Palette.piece(render.activeKind, skin: skin).opacity(0.45)), lineWidth: max(1, cell * 0.06))
            }
        }

        // 当前方块
        for point in render.activeCells {
            guard point.y >= 0 else { continue }
            let rect = CGRect(
                x: originX + CGFloat(point.x) * cell,
                y: originY + CGFloat(point.y) * cell,
                width: cell,
                height: cell
            )
            drawBlock(in: &context, rect: rect, cell: cell, kind: render.activeKind)
        }

        // 消行闪光
        if render.flashOn && !render.clearingRows.isEmpty {
            for row in render.clearingRows {
                let rect = CGRect(
                    x: originX,
                    y: originY + CGFloat(row) * cell,
                    width: boardWidth,
                    height: cell
                )
                context.fill(Path(rect), with: .color(Color.white.opacity(0.92)))
            }
        }
    }

    private func drawBlock(in context: inout GraphicsContext, rect: CGRect, cell: CGFloat, kind: PieceKind) {
        let color = Palette.piece(kind, skin: skin)
        if skin == .dmg {
            let path = Path(rect.insetBy(dx: cell * 0.04, dy: cell * 0.04))
            context.fill(path, with: .color(color))
            context.stroke(path, with: .color(Color(hex: 0x0F380F)), lineWidth: 1)
            return
        }
        let box = rect.insetBy(dx: cell * 0.05, dy: cell * 0.05)
        let path = Path(roundedRect: box, cornerRadius: cell * 0.22, style: .continuous)
        context.fill(path, with: .color(color))
        context.drawLayer { layer in
            layer.clip(to: path)
            layer.fill(
                Path(box),
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.30), Color.white.opacity(0.02)]),
                    startPoint: CGPoint(x: box.midX, y: box.minY),
                    endPoint: CGPoint(x: box.midX, y: box.maxY)
                )
            )
        }
        context.stroke(path, with: .color(Color.white.opacity(0.18)), lineWidth: 1)
    }
}

/// 下一个方块预览
struct NextPieceView: View {
    let kind: PieceKind
    let skin: Skin

    var body: some View {
        Canvas { context, size in
            let cells = kind.states[0]
            let maxX = cells.map(\.x).max() ?? 0
            let maxY = cells.map(\.y).max() ?? 0
            let boxW = CGFloat(maxX + 1)
            let boxH = CGFloat(maxY + 1)
            let cell = min(size.width / 4.6, size.height / 3.6)
            let offsetX = (size.width - boxW * cell) / 2
            let offsetY = (size.height - boxH * cell) / 2
            for point in cells {
                let rect = CGRect(
                    x: offsetX + CGFloat(point.x) * cell,
                    y: offsetY + CGFloat(point.y) * cell,
                    width: cell,
                    height: cell
                )
                let box = rect.insetBy(dx: cell * 0.06, dy: cell * 0.06)
                let path = Path(roundedRect: box, cornerRadius: skin == .modern ? cell * 0.22 : 1, style: .continuous)
                context.fill(path, with: .color(Palette.piece(kind, skin: skin)))
                if skin == .modern {
                    context.stroke(path, with: .color(Color.white.opacity(0.2)), lineWidth: 1)
                }
            }
        }
    }
}
