//
//  PopUp.swift
//  Punty
//
//  Created by Lorenzo Cerato on 17/08/25.
//

import Foundation
import SwiftUI

struct PopUp: View {
    var icon: String
    var color: Color = .black
    var content: String
    
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
            
            Text("\(content)")
        }
        .padding(12)
        .padding(.horizontal, 4)
        .background(
            Capsule()
                .pillowMaterial()
        )
        .font(.system(size: 12, weight: .medium))
    }
}

import SwiftUI

import SwiftUI

struct PopUpNotification: ViewModifier {
    @Binding var isPresented: Bool
    let icon: String
    let color: Color
    let content: String
    let duration: TimeInterval
    
    @State private var offset: CGFloat = -200 // start above
    @State private var opacity: Double = 0.0  // start invisible
    
    func body(content view: Content) -> some View {
        ZStack {
            view
            
            if isPresented {
                VStack {
                    PopUp(icon: icon, color: color, content: content)
                        .offset(y: offset)
                        .opacity(opacity)
                        .zIndex(1)
                    Spacer()
                }
                .padding(.top, 10)
                .onAppear {
                    // Animate in
                    withAnimation(.smooth) {
                        offset = 0
                        opacity = 1
                    }
                    // Schedule hide
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                        withAnimation(.smooth) {
                            offset = -200
                            opacity = 0
                        }
                        // Remove from view after animation
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            isPresented = false
                        }
                    }
                }
            }
        }
    }
}

extension View {
    func popUpNotification(isPresented: Binding<Bool>,
                           icon: String,
                           color: Color = .black,
                           content: String,
                           duration: TimeInterval = 2) -> some View {
        self.modifier(PopUpNotification(isPresented: isPresented,
                                        icon: icon,
                                        color: color,
                                        content: content,
                                        duration: duration))
    }
}

struct UseCase: View {
    @State private var showNotification = false
    
    var body: some View {
        VStack {
            Button("Show Notification") {
                withAnimation {
                    showNotification = true
                }
            }
        }
        .popUpNotification(isPresented: $showNotification,
                           icon: "exclamationmark.triangle",
                           color: .red,
                           content: "Non uscire mentre gli appunti vengono generati!",
                           duration: 4)
    }
}


#Preview {
    UseCase()
}
