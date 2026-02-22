//
//  Theme.swift
//  Punty-v2
//
//  Created by Lorenzo Cerato on 01/05/25.
//

import SwiftUI

struct Theme {
    struct Colors {
        static let accent = Color("Accent")
    }
    
    struct Note {
        static let scale: CGFloat = 0.435
        static let width: CGFloat = 175
        static let ratio: CGFloat = 0.92
        static let radius: CGFloat = 20
    }
    
    struct Saturation {
        static let primary: CGFloat = 0.92
        
        static let gradientTop: CGFloat = 0.13
        static let gradientBottom: CGFloat = 0.08
        
        static let borderTop: CGFloat = 0.05
        static let borderBottom: CGFloat = 0.10
    }
    
    struct Brightness {
        static let primary: CGFloat = 0.72
        
        static let gradientTop: CGFloat = 0.99
        static let gradientBottom: CGFloat = 0.98
        
        static let borderTop: CGFloat = 1
        static let borderBottom: CGFloat = 0.95
    }
    
    struct Radius {
        static let small: CGFloat = 17
    }
}

//For Color(hex: "")
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)

        let r, g, b, a: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (r, g, b, a) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17, 255)
        case 6: // RGB (24-bit)
            (r, g, b, a) = (int >> 16, int >> 8 & 0xFF, int & 0xFF, 255)
        case 8: // ARGB (32-bit)
            (r, g, b, a) = (int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF, int >> 24)
        default:
            (r, g, b, a) = (1, 1, 1, 1)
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
