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
