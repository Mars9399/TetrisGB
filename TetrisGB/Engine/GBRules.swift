import Foundation

/// 场地尺寸（列数 × 行数）。10 × 18 是掌机原版。
struct FieldSize: Equatable, Codable {
    var columns: Int
    var rows: Int

    static let standard = FieldSize(columns: 10, rows: 18)

    /// 主菜单里可选的档位
    static let columnChoices = Array(minColumns...maxColumns)
    static let rowChoices = Array(minRows...maxRows)

    /// 引擎允许的范围（防止极端值把盘面搞崩）
    static let minColumns = 6
    static let maxColumns = 14
    static let minRows = 12
    static let maxRows = 24

    init(columns: Int, rows: Int) {
        self.columns = min(max(columns, Self.minColumns), Self.maxColumns)
        self.rows = min(max(rows, Self.minRows), Self.maxRows)
    }

    var label: String { "\(columns) × \(rows)" }
    var isStandard: Bool { self == Self.standard }
}

/// Game Boy 版俄罗斯方块的硬性参数表。
/// 所有计时以 60Hz 帧为单位，与掌机逐帧逻辑对齐。
enum GBRules {
    /// 掌机原版场地尺寸（默认值；实际尺寸由 FieldSize 决定）
    static let columns = 10
    static let rows = 18

    /// 重力表：每个等级下"下落一格"所需帧数（60Hz）
    /// 共 30 级，从 Lv0 的 53 帧逐步递减到 Lv29 的 1 帧，每级变化更平缓
    static let gravityFrames: [Int] = [
        53, 50, 47, 44, 41, 38, 35, 32, 29, 26,
        24, 22, 20, 18, 16, 14, 12, 10,  8,  7,
         6,  5,  4,  3,  2,  2,  2,  2,  2,  1
    ]

    /// 消行基础分（单 / 双 / 三 / 四行），实际得分再乘以 (等级 + 1)
    static let lineClearScore = [0, 40, 100, 300, 1200]

    /// 左右移动的自动连发：按住 16 帧后，每 6 帧移动一格
    static let dasDelayFrames = 16
    static let dasRepeatFrames = 6

    /// 软降：按住下方向每 2 帧下落一格（且不会慢于当前重力）
    static let softDropFrames = 2

    /// 消行闪烁动画总帧数
    static let lineClearFrames = 26

    /// A-TYPE 通关线数（掌机原版 150 行发射火箭，这里把长局目标拉到 300 行）
    static let aTypeTarget = 300
    /// B-TYPE 通关线数：仍是掌机原版的 25 行短挑战
    static let bTypeTarget = 25

    /// 等级上限
    static let maxLevel = 29
    /// 每消除多少行升一级
    static let linesPerLevel = 10

    static func gravity(forLevel level: Int) -> Int {
        let clamped = min(max(level, 0), gravityFrames.count - 1)
        return gravityFrames[clamped]
    }

    static func score(forLines count: Int, level: Int) -> Int {
        let base = lineClearScore[min(max(count, 0), 4)]
        return base * (level + 1)
    }
}

struct Challenge: Identifiable {
    let id: Int
    let name: String
    let speed: Int
    let goal: Int
    /// 从底部向上的缺口列，使用标准场地。
    let gaps: [Int]

    static let stages = [
        Challenge(id: 1, name: "初次起飞", speed: 0, goal: 4, gaps: []),
        Challenge(id: 2, name: "双层井", speed: 1, goal: 6, gaps: [4,4]),
        Challenge(id: 3, name: "上行阶梯", speed: 2, goal: 8, gaps: [3,4,5]),
        Challenge(id: 4, name: "四层深井", speed: 4, goal: 10, gaps: [9,9,9,9]),
        Challenge(id: 5, name: "左右换轨", speed: 5, goal: 12, gaps: [2,2,7,7]),
        Challenge(id: 6, name: "折返坡", speed: 6, goal: 14, gaps: [4,5,6,5,4]),
        Challenge(id: 7, name: "双岸穿梭", speed: 8, goal: 16, gaps: [0,0,9,9,9]),
        Challenge(id: 8, name: "星际冲刺", speed: 9, goal: 20, gaps: [2,3,4,5,6])
    ]
    var next: Challenge? { Self.stages.first { $0.id == id + 1 } }
    var recordKey: String { "gb.challenge.best.\(id)" }
}
