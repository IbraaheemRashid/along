import SwiftUI

/// Along's palette. Warm paper behind crisp cards, deep ink, one vivid cobalt for
/// anything you can act on, and green only for "done". The widget shares it.
enum Daybook {
    private static func color(_ day: UInt32, _ night: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }

    /// Page background.
    static let paper = color(0xf4efe4, 0x0e1214)
    /// Cards, sheets' inner groups and floating controls.
    static let surface = color(0xffffff, 0x1a2124)
    static let ink = color(0x14201f, 0xf5f2ea)
    static let muted = color(0x5a6662, 0xa7b2af)
    /// Text, icons and thin strokes you can act on.
    static let cobalt = color(0x1e43c8, 0x9fb5ff)
    /// Solid fills that carry `onCobalt` text.
    static let action = color(0x1e43c8, 0x3e60ec)
    static let onCobalt = Color.white
    /// Quiet cobalt wash: secondary buttons, selected rows and small badges.
    static let tint = color(0xe6ecfd, 0x232e52)
    /// Neutral inset: fields, segmented tracks and icon tiles. Works on paper and on cards.
    static let well = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.09)
            : UIColor(red: 0.35, green: 0.28, blue: 0.15, alpha: 0.09)
    })
    /// Done, and nothing else.
    static let sage = color(0xe1f1e4, 0x1b3428)
    static let leaf = color(0x1b7648, 0x78d8a7)
    /// Needs a look: a passed discard date, low stock, reminders that can't arrive. Always with an icon or words.
    static let caution = color(0xa34a08, 0xf4b56c)
    static let edge = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.10)
            : UIColor(red: 0.29, green: 0.25, blue: 0.19, alpha: 0.11)
    })
    static let shade = Color(red: 0.20, green: 0.16, blue: 0.10)

    /// The cobalt behind focal cards, the paywall and the widget.
    static func hero(_ scheme: ColorScheme) -> LinearGradient {
        LinearGradient(colors: scheme == .dark
                       ? [Color(red: 0.20, green: 0.33, blue: 0.86), Color(red: 0.10, green: 0.18, blue: 0.56)]
                       : [Color(red: 0.18, green: 0.36, blue: 0.91), Color(red: 0.09, green: 0.21, blue: 0.67)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension Text {
    /// Small capital labels. VoiceOver gets the ordinary words, because it can
    /// spell capitals out letter by letter.
    static func caps(_ title: String) -> Text { Text(title.uppercased()).accessibilityLabel(Text(title)) }
}
