import SwiftUI

enum AppTheme {
    static let ink = Color(red: 0.035, green: 0.082, blue: 0.106)
    static let baseBackground = Color(red: 0.048, green: 0.067, blue: 0.102)
    static let sidebar = Color(red: 0.035, green: 0.051, blue: 0.078)
    static let glassTint = Color(red: 0.077, green: 0.104, blue: 0.145)
    static let panelFill = glassTint
    static let controlFill = Color.white.opacity(0.09)
    static let panelStroke = Color.white.opacity(0.14)
    static let selectedStroke = accent.opacity(0.50)
    static let selectedFill = Color(white: 0.16)
    static let primaryText = Color.white.opacity(0.92)
    static let secondaryText = Color.white.opacity(0.68)
    static let tertiaryText = Color.white.opacity(0.56)
    static let accent = Color(red: 0.12, green: 0.57, blue: 0.48)
    static let subtleAccent = Color(red: 0.44, green: 0.95, blue: 0.78)
    static let warning = Color(red: 0.92, green: 0.72, blue: 0.38)
    static let danger = Color(red: 0.94, green: 0.40, blue: 0.36)
    static let success = Color(red: 0.46, green: 0.83, blue: 0.69)
    static let panelShadow = Color.black.opacity(0.40)
    static let thumbnailFill = Color(red: 0.026, green: 0.028, blue: 0.034).opacity(0.88)
}

extension Animation {
    static var pullrMicro: Animation {
        .easeOut(duration: 0.16)
    }

    static var pullrPanel: Animation {
        .easeInOut(duration: 0.24)
    }
}
