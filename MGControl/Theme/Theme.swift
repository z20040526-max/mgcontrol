import SwiftUI

enum MGTheme {
    static let red = Color(red: 0.85, green: 0.03, blue: 0.15)
    static let deepRed = Color(red: 0.45, green: 0.02, blue: 0.08)
    static let ink = Color(red: 0.09, green: 0.09, blue: 0.11)
    static let gray = Color(red: 0.46, green: 0.46, blue: 0.50)
    static let background = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let divider = Color(red: 0.90, green: 0.90, blue: 0.92)
    static let green = Color(red: 0.12, green: 0.64, blue: 0.42)
    static let amber = Color(red: 0.95, green: 0.62, blue: 0.11)
}

extension Color {
    static let mgRed = MGTheme.red
    static let mgDeepRed = MGTheme.deepRed
    static let mgInk = MGTheme.ink
    static let mgGray = MGTheme.gray
    static let mgBackground = MGTheme.background
    static let mgDivider = MGTheme.divider
    static let mgGreen = MGTheme.green
    static let mgAmber = MGTheme.amber
}
