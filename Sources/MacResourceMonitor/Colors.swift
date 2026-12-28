import AppKit
import Observation
import SwiftUI

/// The looks that the user can change. The colours are the same in the chart, in the list and on the menu bar.
@MainActor @Observable
final class Look {
    static let shared = Look()
    static let widths = 0.5...2.0
    private static let usualWidth = 1.0
    static let smoothings = 5.0...60.0
    /// Of six hours, a point on the screen is 25 seconds. Much less than that is a tangle, and much more hides the peaks.
    private static let usualSmoothing = 20.0

    /// As 0xRRGGBB. Nil: the usual one, which is another in the dark.
    var processor: Int? { didSet { save(processor, "colorProcessor") } }
    var graphics: Int? { didSet { save(graphics, "colorGraphics") } }
    var memory: Int? { didSet { save(memory, "colorMemory") } }
    /// Of the lines in the chart.
    var width: Double { didSet { UserDefaults.standard.set(width, forKey: "lineWidth") } }
    /// The bandwidth of the lines of the two processors, in seconds.
    var smoothing: Double { didSet { UserDefaults.standard.set(smoothing, forKey: "smoothing") } }

    private init() {
        let saved = UserDefaults.standard
        processor = saved.object(forKey: "colorProcessor") as? Int
        graphics = saved.object(forKey: "colorGraphics") as? Int
        memory = saved.object(forKey: "colorMemory") as? Int
        let width = saved.object(forKey: "lineWidth") as? Double ?? Self.usualWidth
        self.width = min(max(width, Self.widths.lowerBound), Self.widths.upperBound)
        let smoothing = saved.object(forKey: "smoothing") as? Double ?? Self.usualSmoothing
        self.smoothing = min(max(smoothing, Self.smoothings.lowerBound), Self.smoothings.upperBound)
    }

    var isUsual: Bool { processor == nil && graphics == nil && memory == nil && width == Self.usualWidth && smoothing == Self.usualSmoothing }

    func reset() {
        (processor, graphics, memory) = (nil, nil, nil)
        (width, smoothing) = (Self.usualWidth, Self.usualSmoothing)
    }

    private func save(_ color: Int?, _ key: String) {
        if let color { UserDefaults.standard.set(color, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
    }
}

@MainActor
extension Color {
    // Fixed ones and not the accent colour, which could be one of the others. People who are colour-blind can tell them apart.
    static var processor: Color { Color(nsColor: NSColor(Look.shared.processor, light: 0x2A78D6, dark: 0x3987E5)) }
    static var memory: Color { Color(nsColor: NSColor(Look.shared.memory, light: 0xEB6834, dark: 0xD95926)) }
    static var graphics: Color { Color(nsColor: NSColor(Look.shared.graphics, light: 0x0F7B5F, dark: 0x35A97C)) }

    /// As 0xRRGGBB.
    var hex: Int? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return [color.redComponent, color.greenComponent, color.blueComponent].reduce(0) { $0 << 8 | Int((min(max($1, 0), 1) * 255).rounded()) }
    }
}

@MainActor
extension NSColor {
    // The same for small text on the menu bar, further from its background.
    static var menuBarProcessor: NSColor { menuBar(Look.shared.processor) ?? NSColor(nil, light: 0x1F5FB0, dark: 0x7DB4F5) }
    static var menuBarGraphics: NSColor { menuBar(Look.shared.graphics) ?? NSColor(nil, light: 0x0F7B5F, dark: 0x3CCFB0) }
    static var menuBarMemory: NSColor { menuBar(Look.shared.memory) ?? NSColor(nil, light: 0xB8441A, dark: 0xF79A6E) }

    /// The colour that the user chose, as much lighter or darker as it takes to be read there.
    private static func menuBar(_ hex: Int?) -> NSColor? {
        hex.map { hex in
            NSColor(name: nil) { appearance in
                let isDark = appearance.isDark, color = NSColor(hex: hex), end = isDark ? NSColor.white : .black
                let steps = stride(from: 0, through: 1, by: 0.05).lazy.compactMap { color.blended(withFraction: $0, of: end) }
                return steps.first { isDark ? $0.luminance >= 0.35 : $0.luminance <= 0.16 } ?? color
            }
        }
    }
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { [.darkAqua, .vibrantDark].contains($0) } == true }
}

private extension NSColor {
    /// The chosen one, or one for each appearance.
    convenience init(_ chosen: Int?, light: Int, dark: Int) {
        self.init(name: nil) { NSColor(hex: chosen ?? ($0.isDark ? dark : light)) }
    }

    convenience init(hex: Int) {
        self.init(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
    }

    /// How light it looks, from 0 to 1, as WCAG defines it.
    var luminance: Double {
        guard let color = usingColorSpace(.sRGB) else { return 0 }
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }
}
