import AppKit
import SwiftUI

/// Two looks that follow the Mac. Daylight (light): white, sea blue, the keeper
/// framed in blue. Darkroom (dark): neutral charcoal where only the keeper stays
/// lit, and coral for the one big action. Chosen by the owner from three
/// directions on 2026-12-20. Text meets WCAG AA (4.5:1) on every surface it
/// sits on; ThemeTests measures it.
public enum Theme {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }

    /// (light, dark)
    typealias Pair = (UInt32, UInt32)
    static let bgHex: Pair = (0xFFFFFF, 0x1A1A1D)
    static let sideHex: Pair = (0xEEF4F8, 0x232327)
    /// The sidebar row you're on.
    static let pickHex: Pair = (0xD5E3EC, 0x3A3A40)
    static let cardHex: Pair = (0xFFFFFF, 0x2A2A2F)
    static let inkHex: Pair = (0x10202C, 0xF4F2EE)
    static let mutedHex: Pair = (0x566672, 0xA5A3A0)
    static let lineHex: Pair = (0xD5DEE5, 0x45454C)
    /// The keeper's frame and the word Keep.
    static let keepHex: Pair = (0x0A6699, 0xF4F2EE)
    static let accentHex: Pair = (0x0A6699, 0xFF8468)
    static let onAccentHex: Pair = (0xFFFFFF, 0x2A0F08)
    static let softHex: Pair = (0xDDEDF6, 0x33292A)
    static let delHex: Pair = (0xB3372A, 0xFF9A82)

    public static let bg = dynamic(bgHex.0, bgHex.1)
    public static let side = dynamic(sideHex.0, sideHex.1)
    public static let pick = dynamic(pickHex.0, pickHex.1)
    public static let card = dynamic(cardHex.0, cardHex.1)
    public static let ink = dynamic(inkHex.0, inkHex.1)
    public static let muted = dynamic(mutedHex.0, mutedHex.1)
    public static let line = dynamic(lineHex.0, lineHex.1)
    public static let keep = dynamic(keepHex.0, keepHex.1)
    public static let accent = dynamic(accentHex.0, accentHex.1)
    public static let onAccent = dynamic(onAccentHex.0, onAccentHex.1)
    public static let soft = dynamic(softHex.0, softHex.1)
    public static let del = dynamic(delHex.0, delHex.1)

    // Five sizes, no sixth.
    public static let title = Font.system(size: 28, weight: .bold)
    public static let item = Font.system(size: 18, weight: .semibold)
    public static let second = Font.system(size: 15)
    public static let button = Font.system(size: 14, weight: .semibold)
    public static let caption = Font.system(size: 13)

    static let photoRadius: CGFloat = 8
}

struct ActionButton: ButtonStyle {
    enum Kind { case primary, accent, danger, plain }
    var kind: Kind = .plain
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let (fill, text): (Color, Color) = switch kind {
        case .primary: (Theme.ink, Theme.bg)
        case .accent: (Theme.accent, Theme.onAccent)
        case .danger: (Theme.del, Theme.bg)
        case .plain: (Theme.card, Theme.ink)
        }
        configuration.label
            .font(Theme.button)
            .padding(.horizontal, 14).frame(height: 34)
            .foregroundStyle(text)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(kind == .plain ? Theme.line : .clear))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Rectangle())
            .fixedSize()
    }
}

/// How a photo looks when it is staying (lit, framed) or going (faded back).
struct Lit: ViewModifier {
    let on: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        content
            .saturation(on ? 1 : dark ? 0.4 : 0.5)
            .overlay(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous)
                .fill(dark ? Color(red: 0.1, green: 0.1, blue: 0.11) : .white).opacity(on ? 0 : dark ? 0.5 : 0.35))
            .overlay(RoundedRectangle(cornerRadius: Theme.photoRadius + 4, style: .continuous)
                .strokeBorder(on ? Theme.keep : .clear, lineWidth: 2.5).padding(-5))
    }
}

/// "1 group", "3 groups".
func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n.formatted()) \(n == 1 ? one : many ?? one + "s")" }
