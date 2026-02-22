//
//  SurveyView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 17/09/25.
//

import SwiftUI

struct SurveyView: View {
    var onContinue: () -> Void
    
    @State private var surveyOption: String? = nil
    @State private var isSubmitting: Bool = false
    @State private var showError: Bool = false
    @State private var errorMessage: String = ""
    
    @State private var titleProgress: CGFloat = 0
    @State private var descriptionProgress: CGFloat = 0
    @State private var opacityProgress: CGFloat = 0
    
    var headerImage: String {
        switch surveyOption {
        case "Studente delle superiori":
            return "book"
        case "Studente universitario":
            return "cap"
        case "Lavoratore o adulto":
            return "worker"
        case "Semplicemente curioso":
            return "curious"
        default:
            return "question"
        }
    }
    
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Image(headerImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190)
                    .id(headerImage)
                    .transition(.blurReplace)
            }
            .animation(.smooth, value: surveyOption)
            .padding(.top, 12)
            
            Text("Ciao! Chi sei?")
                .textRenderer(TitleTextRenderer(progress: titleProgress))
                .font(.largeTitle)
                .fontWeight(.semibold)
                .padding(.top)
            
            Text("Ci aiuterà a fornire un'esperienza migliore.")
                .frame(width: 200)
                .multilineTextAlignment(.center)
                .fontWeight(.semibold)
                .opacity(descriptionProgress)
            
            VStack(spacing: 20) {
                SurveyOption(title: "Studente delle superiori", icon: "book.pages", surveyOption: $surveyOption)
                
                SurveyOption(title: "Studente universitario", icon: "graduationcap", surveyOption: $surveyOption)
                
                SurveyOption(title: "Lavoratore o adulto", icon: "suitcase", surveyOption: $surveyOption)
                
                SurveyOption(title: "Semplicemente curioso", icon: "face.smiling", surveyOption: $surveyOption)
            }
            .padding(.top)
            .padding(.top)
            .opacity(opacityProgress)
            
            Spacer()
        }
        .padding(.horizontal)
        .background(Color(hex: "f4f4f4"))
        .overlay(alignment: .bottom) {
            Button {
                Task {
                    await submitUserTypeAndContinue()
                }
            } label: {
                HStack {
                    Spacer()
                    Text("Continua")
                    Spacer()
                }
                .foregroundStyle(.white)
                .fontWeight(.medium)
                .frame(height: 54)
                .background {
                    Capsule()
                        .fill(surveyOption != nil ? .black : .black.opacity(0.3))
                }
                .padding(.horizontal)
                .shadow(color: .black.opacity(surveyOption != nil ? 0.3 : 0.1), radius: 16, y: 6)
            }
            .disabled(surveyOption == nil)
        }
        .task {
            withAnimation(.smooth(duration: 2)) {
                titleProgress = 1
            }
            
            withAnimation(.smooth(duration: 1).delay(0.2)) {
                descriptionProgress = 0.3
            }
            
            withAnimation(.smooth(duration: 1).delay(0.4)) {
                opacityProgress = 1
            }
        }
    }
    
    private func submitUserTypeAndContinue() async {
        guard let selected = surveyOption else {
            onContinue()
            return
        }

        // get JWT stored by IdentityStore
        let jwt = IdentityStore.getAuthJWT()
        if jwt == nil {
            // Not authenticated: still continue but log an error (shouldn't happen in your flow)
            print("Warning: no JWT available when submitting userType")
            onContinue()
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        guard let url = URL(string: "https://punty-server-ezyw.onrender.com/user/usertype") else {
            errorMessage = "URL non valido"
            showError = true
            onContinue()
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(jwt!)", forHTTPHeaderField: "Authorization")

        let body = ["userType": selected]
        do {
            req.httpBody = try JSONEncoder().encode(body)
        } catch {
            errorMessage = "Errore interno: \(error.localizedDescription)"
            showError = true
            onContinue()
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode {
                // Success -> proceed to next onboarding step
                onContinue()
                return
            } else {
                let bodyText = String(data: data, encoding: .utf8) ?? "<no body>"
                errorMessage = "Server error: \((response as? HTTPURLResponse)?.statusCode ?? -1). \(bodyText)"
                showError = true
                // fallback: still continue (you can change this behavior if you prefer to block progression)
                onContinue()
                return
            }
        } catch {
            errorMessage = "Errore di rete: \(error.localizedDescription)"
            showError = true
            onContinue()
            return
        }
    }
}

struct SurveyOption: View {
    var title: String
    var icon: String
    @Binding var surveyOption: String?
    
    var isSelected: Bool {
        surveyOption == title
    }
    
    var body: some View {
        Button {
            surveyOption = title
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .frame(width: 24)
                    .opacity(0.3)
                    .font(.system(size: 16))
                
                Text(title)
                
                Spacer()
                
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle.fill")
                    .foregroundStyle(isSelected ? .black : .black.opacity(0.1))
                    .font(.system(size: 22))
                    .animation(.smooth, value: isSelected)
            }
            .foregroundStyle(.black)
            .padding(.horizontal)
            .frame(height: 54)
            .background {
                Capsule()
                    .pillowMaterial()
                    .animation(.smooth, value: isSelected)
            }
        }
    }
}

#Preview {
    SurveyView(onContinue: {})
}
