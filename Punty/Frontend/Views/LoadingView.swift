//
//  LoadingView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 03/09/25.
//

import Foundation
import SwiftUI

struct LoadingView: View {
    private let messages = [
        "Stirando le orecchie ai quaderni...",
        "Lucidando le copertine...",
        "Riordinando i fogli volanti..."
    ]
    
    @State private var randomMessage: String = ""
    
    var body: some View {
        VStack {
            Spacer()
            
            HStack {
                Spacer()
                Image("Logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 100)
                Spacer()
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 4) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                        .opacity(0.7)
                    
                    Text(randomMessage)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .opacity(0.5)
                }
                .offset(y: 50)
            }
            
            Spacer()
        }
        .background(.black)
        .ignoresSafeArea()
        .onAppear {
            randomMessage = messages.randomElement() ?? "Caricando..."
        }
    }
}

#Preview {
    LoadingView()
}
