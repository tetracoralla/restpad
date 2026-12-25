import SwiftUI

enum SpatialTheme {
    // Luminous pure-white gallery canvas
    static let canvasCenter = Color.white
    static let canvasEdge = Color(red: 0.968, green: 0.976, blue: 0.988) // #F7F9FC

    // Floating white surfaces
    static let cardFill = Color.white.opacity(0.94)
    static let cardSubtleFill = Color(red: 0.972, green: 0.980, blue: 0.990)
    static let hairline = Color(red: 0.886, green: 0.910, blue: 0.941)       // #E2E8F0
    static let hairlineStrong = Color(red: 0.796, green: 0.835, blue: 0.882) // #CBD5E1
    static let cardShadow = Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.065)
    static let modalShadow = Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.13)

    // Architectural line-art ink
    static let ink = Color(red: 0.067, green: 0.094, blue: 0.153)            // #111827
    static let inkSecondary = Color(red: 0.322, green: 0.376, blue: 0.467)   // #526077
    static let inkMuted = Color(red: 0.553, green: 0.608, blue: 0.690)       // #8D9BB0

    // Futuristic restrained signal accents
    static let cobalt = Color(red: 0.0, green: 0.400, blue: 1.0)             // #0066FF
    static let cobaltSoft = Color(red: 0.0, green: 0.400, blue: 1.0).opacity(0.09)
    static let emerald = Color(red: 0.020, green: 0.588, blue: 0.412)        // #059669
    static let emeraldSoft = Color(red: 0.020, green: 0.588, blue: 0.412).opacity(0.10)
    static let amber = Color(red: 0.851, green: 0.467, blue: 0.024)          // #D97706
    static let amberSoft = Color(red: 0.851, green: 0.467, blue: 0.024).opacity(0.10)
    static let violet = Color(red: 0.486, green: 0.227, blue: 0.929)         // #7C3AED
    static let violetSoft = Color(red: 0.486, green: 0.227, blue: 0.929).opacity(0.10)
    static let coral = Color(red: 0.882, green: 0.114, blue: 0.282)          // #E11D48
    static let coralSoft = Color(red: 0.882, green: 0.114, blue: 0.282).opacity(0.09)
}
