import Foundation

/// 棋盘坐标（原点左上，y 向下）
struct GridPoint: Hashable {
    var x: Int
    var y: Int
}

private func p(_ x: Int, _ y: Int) -> GridPoint { GridPoint(x: x, y: y) }

/// 七种方块。旋转状态与 Game Boy 版一致：
/// - 每种方块只保留掌机实际存在的旋转形态（I 两种、S/Z 两种、O 一种、T/J/L 四种）
/// - 旋转轴固定在包围盒中心，**没有任何踢墙补偿**，撞墙即旋转失败
enum PieceKind: Int, CaseIterable, Codable {
    case i = 0
    case o = 1
    case t = 2
    case s = 3
    case z = 4
    case j = 5
    case l = 6

    var letter: String {
        switch self {
        case .i: return "I"
        case .o: return "O"
        case .t: return "T"
        case .s: return "S"
        case .z: return "Z"
        case .j: return "J"
        case .l: return "L"
        }
    }

    /// 10 列场地下的出生列（掌机中 3 格宽方块落在第 3~5 列，I 落在 3~6 列，O 落在 4~5 列）。
    /// 引擎对任意列数用 `(columns - boxWidth) / 2` 居中出生，10 列时结果与此一致。
    var spawnX: Int {
        switch self {
        case .o: return 4
        default: return 3
        }
    }

    /// 各旋转状态下的相对格坐标
    var states: [[GridPoint]] {
        switch self {
        case .i:
            return [
                [p(0, 0), p(1, 0), p(2, 0), p(3, 0)],
                [p(2, 0), p(2, 1), p(2, 2), p(2, 3)]
            ]
        case .o:
            return [
                [p(0, 0), p(1, 0), p(0, 1), p(1, 1)]
            ]
        case .t:
            return [
                [p(1, 0), p(0, 1), p(1, 1), p(2, 1)],
                [p(1, 0), p(1, 1), p(2, 1), p(1, 2)],
                [p(0, 1), p(1, 1), p(2, 1), p(1, 2)],
                [p(1, 0), p(0, 1), p(1, 1), p(1, 2)]
            ]
        case .s:
            return [
                [p(1, 0), p(2, 0), p(0, 1), p(1, 1)],
                [p(1, 0), p(1, 1), p(2, 1), p(2, 2)]
            ]
        case .z:
            return [
                [p(0, 0), p(1, 0), p(1, 1), p(2, 1)],
                [p(2, 0), p(2, 1), p(1, 1), p(1, 2)]
            ]
        case .j:
            return [
                [p(0, 0), p(0, 1), p(1, 1), p(2, 1)],
                [p(1, 0), p(2, 0), p(1, 1), p(1, 2)],
                [p(0, 1), p(1, 1), p(2, 1), p(2, 2)],
                [p(0, 2), p(1, 0), p(1, 1), p(1, 2)]
            ]
        case .l:
            return [
                [p(2, 0), p(0, 1), p(1, 1), p(2, 1)],
                [p(1, 0), p(1, 1), p(1, 2), p(2, 2)],
                [p(0, 1), p(1, 1), p(2, 1), p(0, 2)],
                [p(0, 0), p(1, 0), p(1, 1), p(1, 2)]
            ]
        }
    }

    /// 该方块的包围盒宽度，用于预览区居中
    var boxWidth: Int {
        switch self {
        case .i: return 4
        case .o: return 2
        default: return 3
        }
    }
}
