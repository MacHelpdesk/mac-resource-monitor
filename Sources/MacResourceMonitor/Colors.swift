import SwiftUI

extension Color {
    // Fixed ones and not the accent colour, which could be one of the others. People who are colour-blind can tell them apart.
    static let processor = Color(nsColor: NSColor(light: 0x2A78D6, dark: 0x3987E5))
    static let memory = Color(nsColor: NSColor(light: 0xEB6834, dark: 0xD95926))
    static let graphics = Color(nsColor: NSColor(light: 0x0F7B5F, dark: 0x35A97C))
}

extension NSColor {
    // The same for small text on the menu bar, further from its background.
    static let menuBarProcessor = NSColor(light: 0x1F5FB0, dark: 0x7DB4F5)
    static let menuBarGraphics = NSColor(light: 0x0F7B5F, dark: 0x3CCFB0)
    static let menuBarMemory = NSColor(light: 0xB8441A, dark: 0xF79A6E)

    fileprivate convenience init(light: Int, dark: Int) {
        self.init(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { [.darkAqua, .vibrantDark].contains($0) } == true ? dark : light
            return NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
        }
    }
}
