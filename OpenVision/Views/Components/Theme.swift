// OpenVision - Theme.swift
// Cream, peach, lavender, and lime. The prototype palette for the Jarvis shell.

import SwiftUI

enum Theme {
    static let ink = Color(red: 0.086, green: 0.075, blue: 0.067)
    static let inkSoft = Color(red: 0.361, green: 0.337, blue: 0.306)
    static let lime = Color(red: 0.890, green: 1.0, blue: 0.573)
    static let limeDeep = Color(red: 0.784, green: 0.918, blue: 0.384)
    static let lavender = Color(red: 0.769, green: 0.714, blue: 0.957)
    static let peach = Color(red: 0.953, green: 0.702, blue: 0.604)
    static let cream = Color(red: 0.965, green: 0.945, blue: 0.902)
    static let paper = Color(red: 1.0, green: 0.980, blue: 0.953)
    static let provider = Color(red: 0.427, green: 0.357, blue: 0.839)

    /// Selected controls, checkmarks, and the talking mark.
    static let accent = Color(red: 0.427, green: 0.357, blue: 0.839)
    static let accentBright = lime
    static let accentDeep = ink
    static let glow = lime

    static let bg = cream
    static let bgElevated = paper
    static let bgElevatedStroke = ink.opacity(0.08)

    static let textPrimary = ink
    static let textSecondary = inkSoft
    static let heading = ink

    static var buttonGradient: LinearGradient {
        LinearGradient(colors: [lime, limeDeep], startPoint: .top, endPoint: .bottom)
    }

    static var ringGradient: AngularGradient {
        AngularGradient(colors: [peach, lavender, lime, peach], center: .center)
    }

    static var loopGradient: LinearGradient {
        LinearGradient(colors: [peach, lavender], startPoint: .leading, endPoint: .trailing)
    }

    static func glowGradient(_ opacity: Double = 0.9) -> RadialGradient {
        RadialGradient(
            colors: [peach.opacity(opacity), lavender.opacity(opacity * 0.45), .clear],
            center: .center, startRadius: 0, endRadius: 220
        )
    }

    static let glass = paper.opacity(0.78)
}

extension Font {
    static func jarvis(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .custom("DM Sans", size: size).weight(weight)
    }
}
