import SwiftUI
import UIKit
import CoreText

/// Obsidian Aurora design tokens (see designs/obsidian_aurora/DESIGN.md).
nonisolated enum Theme {
    // Surfaces
    static let canvas = Color(hex: 0x0B0F17)
    static let surface1 = Color(hex: 0x131A26)
    static let surface2 = Color(hex: 0x1A2234)
    static let surfaceOverlay = Color(hex: 0x242F45)
    static let hairline = Color.white.opacity(0.08)

    // Text
    static let textPrimary = Color(hex: 0xF8FAFC)
    static let textSecondary = Color(hex: 0x94A3B8)
    static let textTertiary = Color(hex: 0x475569)

    // Jewel accents
    static let violet = Color(hex: 0x8B5CF6)
    static let violetSoft = Color(hex: 0xD0BCFF)
    static let violetDeep = Color(hex: 0x7C3AED)
    static let cyan = Color(hex: 0x06B6D4)
    static let cyanSoft = Color(hex: 0x4CD7F6)
    static let emerald = Color(hex: 0x10B981)
    static let emeraldSoft = Color(hex: 0x4EDEA3)
    static let amber = Color(hex: 0xF59E0B)
    static let rose = Color(hex: 0xF43F5E)
    static let roseSoft = Color(hex: 0xFFB4AB)
    static let roseDeep = Color(hex: 0x93000A)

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
    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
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
