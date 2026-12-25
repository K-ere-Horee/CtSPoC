//
//  Theme.swift
//  World
//

import SwiftUI

extension Color {
    init(hex: String) {
        var hexString = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexString = hexString.replacingOccurrences(of: "#", with: "")

        var value: UInt64 = 0
        Scanner(string: hexString).scanHexInt64(&value)

        let a, r, g, b: UInt64
        switch hexString.count {
        case 8:
            (a, r, g, b) = ((value >> 24) & 0xff, (value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff)
        default:
            (a, r, g, b) = (255, (value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

enum Theme {
    static let buttonFill = Color(hex: "342B21")
    static let buttonLabel = Color(hex: "EBE2D8")
    static let buttonLabelShadow = Color(hex: "574420")
}

extension Font {
    static func fredoka(_ size: CGFloat) -> Font {
        .custom("Fredoka-Regular", size: size)
    }

    static func fredokaBold(_ size: CGFloat) -> Font {
        .custom("Fredoka-Bold", size: size)
    }
}

struct ShadowedLabel: View {
    let text: String
    let font: Font
    let color: Color
    let shadowColor: Color
    var shadowOffset: CGSize = CGSize(width: 0, height: 2)

    var body: some View {
        ZStack {
            Text(text)
                .font(font)
                .foregroundStyle(shadowColor)
                .offset(shadowOffset)
            Text(text)
                .font(font)
                .foregroundStyle(color)
        }
    }
}
