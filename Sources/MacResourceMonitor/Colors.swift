import SwiftUI

extension Color {
    // Fixed ones and not the accent colour, which could be the other of the two. People who are colour-blind can tell them apart.
    static let processor = Color(light: 0x2A78D6, dark: 0x3987E5)
    static let memory = Color(light: 0xEB6834, dark: 0xD95926)

    private init(light: Int, dark: Int) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
        })
    }
}
