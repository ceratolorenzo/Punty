//
//  PillowMaterial.swift
//  Punty
//
//  Created by Lorenzo Cerato on 13/08/25.
//

import SwiftUI

extension Shape {
    func pillowMaterial(border: Double = 2, shadow: Bool = true) -> some View {
        self
            .fill(.pillowBackground)
            .overlay(
                self
                    .stroke(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(hex: "#ffffff"),
                                Color(hex: "#fafafa")
                            ]),
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: border
                    )
            )
            .applyIf(shadow) {
                $0.shadow(
                    color: Color.black.opacity(0.05),
                    radius: 12,
                    x: 0,
                    y: 10
                )
            }
    }
    
    func goldenMaterial(border: Double, shadow: Bool = true) -> some View {
        self
            .fill(
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(hex: "E9B73E"),
                        Color(hex: "FAD67E")
                    ]),
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay(
                self
                    .stroke(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(hex: "F5C86B"),
                                Color(hex: "FCE3A3")
                            ]),
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        lineWidth: border
                    )
            )
            .applyIf(shadow) {
                $0.shadow(
                    color: Color(hex: "B76B00").opacity(0.3),
                    radius: 14,
                    x: 0,
                    y: 4
                )
            }
    }
    
    func skyMaterial(mist: Double = 6) -> some View {
        self
            .fill(
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(hex: "00C6FF"),
                        Color(hex: "0072FF")
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .shadow(.inner(color: .white.opacity(0.9), radius: mist, y: 2))
            )
            .overlay(
                self
                    .stroke(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(hex: "FFFFFF").opacity(0.5),
                                Color(hex: "00C6FF").opacity(0.3)
                            ]),
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: Color(hex: "00C6FF").opacity(0.15),
                radius: 16,
                y: 4
            )
    }
    
    func postItMaterial(hue: Double) -> some View {
        self
            .fill(
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(hue: hue, saturation: Theme.Saturation.gradientTop, brightness: Theme.Brightness.gradientTop),
                        Color(hue: hue, saturation: Theme.Saturation.gradientBottom, brightness: Theme.Brightness.gradientBottom)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                self
                    .stroke(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(hue: hue, saturation: Theme.Saturation.borderTop, brightness: Theme.Brightness.borderTop),
                                Color(hue: hue, saturation: Theme.Saturation.borderBottom, brightness: Theme.Brightness.borderBottom)
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
    }
}

extension View {
    @ViewBuilder
    func applyIf<T: View>(_ condition: Bool, transform: (Self) -> T) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
}
