import SwiftUI
import UIKit
import CoreText

/// Obsidian Aurora design tokens (see designs/obsidian_aurora/DESIGN.md).
nonisolated enum Theme {
    // Every token resolves per appearance: Obsidian Aurora (dark) / Aurora Light (light).

    // Surfaces
    static let canvas = Color(dark: 0x0B0F17, light: 0xF8FAFC)
    static let surface1 = Color(dark: 0x131A26, light: 0xFFFFFF)
    static let surface2 = Color(dark: 0x1A2234, light: 0xF1F5F9)
    static let surfaceOverlay = Color(dark: 0x242F45, light: 0xE2E8F0)
    static let hairline = Color(dark: 0xFFFFFF, darkOpacity: 0.08, light: 0x0F172A, lightOpacity: 0.09)

    // Text
    static let textPrimary = Color(dark: 0xF8FAFC, light: 0x0F172A)
    static let textSecondary = Color(dark: 0x94A3B8, light: 0x475569)
    static let textTertiary = Color(dark: 0x475569, light: 0x94A3B8)

    // Jewel accents ("soft" variants are the readable-on-canvas tone of each accent)
    static let violet = Color(dark: 0x8B5CF6, light: 0x7C3AED)
    static let violetSoft = Color(dark: 0xD0BCFF, light: 0x6D28D9)
    static let violetDeep = Color(dark: 0x7C3AED, light: 0x6D28D9)
    /// Text/icons placed on a `violetSoft` fill.
    static let onViolet = Color(dark: 0x23005C, light: 0xFFFFFF)
    static let cyan = Color(dark: 0x06B6D4, light: 0x0891B2)
    static let cyanSoft = Color(dark: 0x4CD7F6, light: 0x0E7490)
    static let emerald = Color(dark: 0x10B981, light: 0x059669)
    static let emeraldSoft = Color(dark: 0x4EDEA3, light: 0x047857)
    static let amber = Color(dark: 0xF59E0B, light: 0xB45309)
    static let rose = Color(dark: 0xF43F5E, light: 0xE11D48)
    static let roseSoft = Color(dark: 0xFFB4AB, light: 0xBE123C)
    static let roseDeep = Color(hex: 0x93000A)

    /// Card shadow: invisible on dark (glows do the work), soft ambient lift on light.
    static let cardShadow = Color(dark: 0x000000, darkOpacity: 0, light: 0x0F172A, lightOpacity: 0.06)

    /// The stripe on the left of a task card, in the palette chosen in Settings → Appearance.
    /// Overdue cards keep their red stripe.
    static func stripe(for id: UUID, category: TaskCategory, palette: CardPalette, overdue: Bool = false) -> AnyShapeStyle {
        if overdue { return AnyShapeStyle(rose) }
        switch palette {
        case .category:
            return AnyShapeStyle(color(for: category))
        case .gradient:
            let pair = CardPalette.gradients[stableIndex(for: id, count: CardPalette.gradients.count)]
            return AnyShapeStyle(LinearGradient(colors: [pair.0, pair.1], startPoint: .top, endPoint: .bottom))
        default:
            let colors = palette.colors
            return AnyShapeStyle(colors[stableIndex(for: id, count: colors.count)])
        }
    }

    /// Picks the same entry for a task everywhere and across launches: a 32-bit rolling hash over
    /// the id's 16 bytes. The web app computes the same one.
    static func stableIndex(for id: UUID, count: Int) -> Int {
        let u = id.uuid
        let bytes = [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7, u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15]
        let hash = bytes.reduce(UInt32(0)) { $0 &* 31 &+ UInt32($1) }
        return Int(hash % UInt32(max(count, 1)))
    }

    static func color(for category: TaskCategory) -> Color {
        switch category {
        case .focus: emerald
        case .work: violet
        case .meeting: cyan
        case .personal: amber
        case .health: rose
        }
    }

    static func color(for priority: TaskPriority) -> Color {
        switch priority {
        case .none: textSecondary
        case .low: cyanSoft
        case .medium: emeraldSoft
        case .high: roseSoft
        case .urgent: amber
        }
    }

    static func color(for status: DayStatus) -> Color {
        switch status {
        case .inProgress: cyanSoft
        case .pending: rose
        case .allDone: emeraldSoft
        }
    }

    // MARK: Typography

    /// Space Grotesk – headlines, numerals, time codes.
    static func display(_ size: CGFloat, _ weight: CGFloat = 600) -> Font {
        variableFont(postScriptName: "SpaceGrotesk-Light", size: size, weight: weight, fallbackDesign: .rounded)
    }

    /// Manrope – body copy, labels, controls.
    static func body(_ size: CGFloat, _ weight: CGFloat = 500) -> Font {
        variableFont(postScriptName: "Manrope-ExtraLight", size: size, weight: weight, fallbackDesign: .default)
    }

    private static let registerFonts: Void = {
        for name in ["SpaceGrotesk", "Manrope"] {
            for bundle in [Bundle.main] + Bundle.allBundles {
                if let url = bundle.url(forResource: name, withExtension: "ttf") {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                    break
                }
            }
        }
    }()

    private static func variableFont(postScriptName: String, size: CGFloat, weight: CGFloat,
                                     fallbackDesign: Font.Design) -> Font {
        _ = registerFonts
        let wghtAxis = 0x7767_6874 // 'wght'
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: postScriptName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wghtAxis: weight],
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        guard font.fontName.hasPrefix(postScriptName.split(separator: "-").first ?? "") else {
            return .system(size: size, weight: systemWeight(weight), design: fallbackDesign)
        }
        return Font(font)
    }

    private static func systemWeight(_ w: CGFloat) -> Font.Weight {
        switch w {
        case ..<350: .regular
        case ..<550: .medium
        case ..<650: .semibold
        default: .bold
        }
    }
}

extension Color {
    /// A color that switches with the resolved appearance (follows the in-app Appearance setting).
    nonisolated init(dark: UInt32, darkOpacity: Double = 1, light: UInt32, lightOpacity: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkOpacity)
                : UIColor(hex: light, alpha: lightOpacity)
        })
    }

    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension UIColor {
    nonisolated convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Shared small views

/// Pill-shaped category/priority tag.
struct TagPill: View {
    var text: String
    var color: Color
    var filled = true

    var body: some View {
        Text(text.uppercased())
            .font(Theme.body(10, 750))
            .tracking(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(filled ? 0.16 : 0)))
            .overlay(Capsule().strokeBorder(color.opacity(filled ? 0 : 0.4), lineWidth: 1))
    }
}

/// 20pt squircle checkbox (Emerald when checked).
struct CheckSquare: View {
    var isOn: Bool
    var tint: Color = Theme.emerald
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(isOn ? tint : Color.clear)
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .strokeBorder(isOn ? tint : Theme.textSecondary.opacity(0.7), lineWidth: 1.5)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .heavy))
                    .foregroundStyle(Theme.canvas)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: isOn ? tint.opacity(0.5) : .clear, radius: 6)
    }
}

// MARK: - Card stripe palettes

/// Colors for the stripe on task cards (Settings → Appearance → Card colors). Besides the
/// category colors, each palette spreads tasks over a set of colors that suit the theme;
/// the darker ones have a light-mode and a dark-mode shade.
nonisolated enum CardPalette: String, CaseIterable, Identifiable {
    case category, pastel, aurora, sunset, ocean, gradient

    var id: String { rawValue }

    var label: String {
        switch self {
        case .category: "Category"
        case .pastel: "Pastel"
        case .aurora: "Aurora"
        case .sunset: "Sunset"
        case .ocean: "Ocean"
        case .gradient: "Gradient"
        }
    }

    var detail: String {
        switch self {
        case .category: "The stripe shows the task's category."
        case .pastel: "Soft pastels, one per task."
        case .aurora: "Violets, cyans and greens from the app's theme, one per task."
        case .sunset: "Warm roses, oranges and ambers, one per task."
        case .ocean: "Blues and teals, one per task."
        case .gradient: "Two theme colors blended, one pair per task."
        }
    }

    /// The colors tasks are spread over (category: the five category colors, for previews).
    var colors: [Color] {
        switch self {
        case .category:
            return TaskCategory.allCases.map(Theme.color(for:))
        case .pastel:
            return [0xF9A8D4, 0xFDBA74, 0xFDE68A, 0x86EFAC, 0x7DD3FC,
                    0xC4B5FD, 0xA5B4FC, 0x5EEAD4, 0xFCA5A5, 0xBEF264].map { Color(hex: $0) }
        case .aurora:
            return [(0x8B5CF6, 0x7C3AED), (0x818CF8, 0x4F46E5), (0x22D3EE, 0x0891B2), (0x38BDF8, 0x0284C7),
                    (0x2DD4BF, 0x0D9488), (0x34D399, 0x059669), (0xE879F9, 0xC026D3), (0xC084FC, 0x9333EA)]
                .map { Color(dark: $0.0, light: $0.1) }
        case .sunset:
            return [(0xFB7185, 0xE11D48), (0xFB923C, 0xEA580C), (0xFBBF24, 0xD97706),
                    (0xF472B6, 0xDB2777), (0xF87171, 0xDC2626), (0xFDA4AF, 0xF43F5E)]
                .map { Color(dark: $0.0, light: $0.1) }
        case .ocean:
            return [(0x60A5FA, 0x2563EB), (0x38BDF8, 0x0284C7), (0x22D3EE, 0x0891B2),
                    (0x2DD4BF, 0x0D9488), (0x818CF8, 0x4F46E5), (0x93C5FD, 0x3B82F6)]
                .map { Color(dark: $0.0, light: $0.1) }
        case .gradient:
            return Self.gradients.map(\.0)
        }
    }

    /// Top and bottom colors of the gradient stripes, all from the theme.
    static var gradients: [(Color, Color)] {
        [(Theme.violet, Theme.cyan), (Theme.cyan, Theme.emerald), (Color(dark: 0xE879F9, light: 0xC026D3), Theme.violet),
         (Color(dark: 0x818CF8, light: 0x4F46E5), Color(dark: 0x38BDF8, light: 0x0284C7)),
         (Theme.rose, Theme.amber), (Theme.emerald, Color(dark: 0x2DD4BF, light: 0x0D9488))]
    }
}
