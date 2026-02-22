//
//  GiftStreakView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 26/09/25.
//

import SwiftUI

struct GiftAccountStreakView: View {
    var weeks: Int
    
    var body: some View {
        VStack {
            WeekBadge(week: 0, type: .gift)
            
            HStack {
                Text("Raggiungi ")
                    .foregroundStyle(.black.opacity(0.3)) +
                Text("\(weeks) settimane")
                    .foregroundStyle(.black) +
                Text(" di streak per ottenere:")
                    .foregroundStyle(.black.opacity(0.3))
            }
            .font(.system(size: 24))
            .fontWeight(.medium)
            .frame(width: 300)
            .multilineTextAlignment(.center)
            .padding(.top)
            
            Spacer(minLength: 0)
            
            HStack(spacing: 4) {
                Image(systemName: "laurel.leading")
                    .font(.system(size: 30))
                
                if weeks == 4 {
                    Text("2h")
                        .font(.largeTitle)
                        .fontWeight(.medium)
                } else {
                    Text("4h")
                        .font(.largeTitle)
                        .fontWeight(.medium)
                }
                
                Image(systemName: "laurel.trailing")
                    .font(.system(size: 30))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(20)
            .padding(.horizontal, 4)
            .background {
                Capsule()
                    .skyMaterial()
            }
            
            Spacer(minLength: 0)
            
            Text("Di registrazione extra!")
                .foregroundStyle(.black)
                .opacity(0.3)
                .fontWeight(.medium)
        }
        .padding()
    }
}

#Preview {
    GiftAccountStreakView(weeks: 4)
}
