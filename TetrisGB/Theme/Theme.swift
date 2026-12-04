import Foundation
import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

/// 掌机壳体颜色。默认黄色，对应截图里的 Brick Game 风格。
enum ConsoleColor: String, CaseIterable, Codable {
    case yellow
    case pink
    case blue
    case gray
    case mint
    case orange

    var label: String {
        switch self {
        case .yellow: return "黄色"
        case .pink: return "粉色"
        case .blue: return "蓝色"
        case .gray: return "灰色"
        case .mint: return "薄荷"
        case .orange: return "橙色"
        }
    }

    /// 壳体主色
    var shell: Color {
        switch self {
        case .yellow: return Color(hex: 0xF7D648)
        case .pink: return Color(hex: 0xF48FB1)
        case .blue: return Color(hex: 0x64B5F6)
        case .gray: return Color(hex: 0xB0BEC5)
        case .mint: return Color(hex: 0x81C784)
        case .orange: return Color(hex: 0xFFAB67)
        }
    }

    /// 壳体稍暗的侧边/阴影色
    var shellDark: Color {
        switch self {
        case .yellow: return Color(hex: 0xE5C230)
        case .pink: return Color(hex: 0xE07A9E)
        case .blue: return Color(hex: 0x52A3E5)
        case .gray: return Color(hex: 0x90A4AE)
        case .mint: return Color(hex: 0x6FB070)
        case .orange: return Color(hex: 0xF09355)
        }
    }

    /// 壳体上的文字/线稿颜色：深棕色系，保证在暖色壳上可读
    var decal: Color {
        Color(hex: 0x6B4C1E).opacity(0.65)
    }

    /// 按钮主色：米白色，呼应老式掌机塑料按键
    var buttonFace: Color { Color(hex: 0xFFFDF5) }

    /// 按钮描边/阴影：壳体同色系深色
    var buttonEdge: Color {
        switch self {
        case .yellow: return Color(hex: 0xD4B028).opacity(0.45)
        case .pink: return Color(hex: 0xC45E82).opacity(0.45)
        case .blue: return Color(hex: 0x3E85C6).opacity(0.45)
        case .gray: return Color(hex: 0x78909C).opacity(0.45)
        case .mint: return Color(hex: 0x4D8A4F).opacity(0.45)
        case .orange: return Color(hex: 0xD97A3A).opacity(0.45)
        }
    }

    /// 屏幕边框颜色：深色，压住壳体
    var screenBezel: Color { Color(hex: 0x2A2518) }

    /// 右侧信息栏卡片背景：半透明白色，在壳体上能浮出来
    var cardBackground: Color { Color.white.opacity(0.78) }

    /// 弹窗卡片背景：接近不透明，避免遮罩下方信息栏透出来
    var overlayBackground: Color { Color(hex: 0xFFFCF3).opacity(0.97) }

    /// 高对比文字：深棕/黑
    var ink: Color { Color(hex: 0x3B2E16) }
    var inkSecondary: Color { Color(hex: 0x6B5D3F) }
    var inkTertiary: Color { Color(hex: 0x9B8C6B) }
}

/// 配色皮肤：现代彩色 / 掌机原味单色
enum Skin: String, CaseIterable, Codable {
    case modern
    case dmg

    var label: String {
        switch self {
        case .modern: return "现代彩色"
        case .dmg: return "掌机绿"
        }
    }
}

enum Palette {
    // MARK: 界面（当未使用掌机壳主题时的兜底）

    static let backgroundTop = Color(hex: 0xF7F8FA)
    static let backgroundBottom = Color(hex: 0xE7EAEF)
    static let card = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x14161A)
    static let inkSecondary = Color(hex: 0x6C7280)
    static let inkTertiary = Color(hex: 0x9AA1AD)
    static let hairline = Color(hex: 0x14161A, alpha: 0.08)
    static let accent = Color(hex: 0x4A67E9)

    // MARK: 屏幕

    static func screen(_ skin: Skin) -> Color {
        switch skin {
        case .modern: return Color(hex: 0x16181D)
        case .dmg: return Color(hex: 0x9BBC0F)
        }
    }

    static func screenEdge(_ skin: Skin) -> Color {
        switch skin {
        case .modern: return Color(hex: 0x000000, alpha: 0.35)
        case .dmg: return Color(hex: 0x0F380F, alpha: 0.25)
        }
    }

    static func grid(_ skin: Skin) -> Color {
        switch skin {
        case .modern: return Color(hex: 0xFFFFFF, alpha: 0.055)
        case .dmg: return Color(hex: 0x0F380F, alpha: 0.12)
        }
    }

    static func emptyWell(_ skin: Skin) -> Color {
        switch skin {
        case .modern: return Color(hex: 0x0E1013)
        case .dmg: return Color(hex: 0x8BAC0F)
        }
    }

    /// 七种方块的现代配色（每种都有独立色相，暗底上可读性好）
    static func piece(_ kind: PieceKind, skin: Skin) -> Color {
        if skin == .dmg { return Color(hex: 0x0F380F) }
        switch kind {
        case .i: return Color(hex: 0x2DD4E8)
        case .o: return Color(hex: 0xF7C948)
        case .t: return Color(hex: 0xA78BFA)
        case .s: return Color(hex: 0x3DDC97)
        case .z: return Color(hex: 0xFB7185)
        case .j: return Color(hex: 0x5B9DFF)
        case .l: return Color(hex: 0xFB923C)
        }
    }

    static func pieceEdge(_ kind: PieceKind, skin: Skin) -> Color {
        skin == .dmg ? Color(hex: 0x0F380F) : piece(kind, skin: skin).opacity(0.55)
    }
}
