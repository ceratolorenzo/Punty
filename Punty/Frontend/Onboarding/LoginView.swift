// LoginView.swift
import SwiftUI
import AuthenticationServices
import UIKit
import GoogleSignIn

struct LoginView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var purchaseManager: PurchaseManager
    
    var onContinue: () -> Void
    
    @State private var isLoading = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 0) {
                Text("Crea un account")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Image("Person")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200, height: 200)
            }
            .padding(.vertical, 12)
            
            VStack(spacing: 16) {
                HStack {
                    SignInWithAppleButton(.signUp, onRequest: { request in
                        request.requestedScopes = []
                    }, onCompletion: { result in
                        handleAppleSignIn(result: result)
                    })
                    .signInWithAppleButtonStyle(.black)
                    .frame(width: 300, height: 46)
                    .background {
                        Capsule()
                            .fill(.black)
                    }
                    .disabled(isLoading)
                }
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background {
                    Capsule()
                }
                
                Button(action: {
                    Task { await startGoogleSignIn() }
                }, label: {
                    HStack {
                        Image("Google")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 16, height: 16)
                        Text("Accedi con Google")
                            .fontWeight(.medium)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .foregroundStyle(.black)
                    .background {
                        Capsule()
                            .fill(.black.opacity(0.1))
                    }
                })
                .disabled(isLoading)
            }
            
            HStack {
                ProgressView()
                    .scaleEffect(0.8)
                    .opacity(0.8)
                Text("Accesso in corso...")
                    .font(.system(size: 14))
                    .opacity(0.5)
            }
            .frame(height: 0)
            .offset(y: 8)
            .opacity(isLoading ? 1 : 0)
            .animation(.smooth(duration: 0.3), value: isLoading)
        }
        .padding()
        .alert("Errore di accesso", isPresented: $showError) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
    }
    
    private func handleAppleSignIn(result: Result<ASAuthorization, Error>) {
        // UI: attiva subito il loading (siamo già sul main thread tipicamente)
        isLoading = true

        switch result {
        case .success(let authResults):
            guard let credential = authResults.credential as? ASAuthorizationAppleIDCredential else {
                Task { @MainActor in
                    isLoading = false
                    errorMessage = "Credenziali Apple non valide"
                    showError = true
                }
                print("handleAppleSignIn: credential non è ASAuthorizationAppleIDCredential")
                return
            }

            // Ottieni identityToken
            guard let tokenData = credential.identityToken else {
                Task { @MainActor in
                    isLoading = false
                    errorMessage = "Impossibile ottenere il token da Apple. Controlla che 'Sign In with Apple' sia abilitato per questo App ID e che il provisioning profile sia aggiornato."
                    showError = true
                }
                print("handleAppleSignIn: identityToken è nil — possibile entitlement/provisioning mancante")
                return
            }

            // Prova a convertire in stringa UTF-8, altrimenti fallback a base64 e logga
            let tokenString: String
            if let utf8 = String(data: tokenData, encoding: .utf8) {
                tokenString = utf8
                print("handleAppleSignIn: identityToken (utf8) length: \(utf8.count)")
            } else {
                tokenString = tokenData.base64EncodedString()
                print("handleAppleSignIn: identityToken non decodificabile come UTF-8 — uso base64 (len: \(tokenString.count))")
            }

            // Invia al server in background
            Task {
                let success = await authManager.registerOrLoginWithApple(identityToken: tokenString)
                await MainActor.run {
                    isLoading = false
                    if success {
                        onContinue()
                    } else {
                        errorMessage = "Errore durante l'accesso con Apple (login server fallito). Controlla i log server per /auth/apple."
                        showError = true
                    }
                }
            }

        case .failure(let error):
            // Rispondi sul main thread in modo sicuro
            Task { @MainActor in
                isLoading = false
                errorMessage = error.localizedDescription
                showError = true
            }
            let ns = error as NSError
            print("handleAppleSignIn: ASAuthorization failed: \(error.localizedDescription) (domain: \(ns.domain), code: \(ns.code))")
        }
    }

    private func startGoogleSignIn() async {
        await MainActor.run { isLoading = true }

        // 1) get presenting VC
        guard let presentingVC = topPresentingViewController() else {
            await MainActor.run {
                isLoading = false
                errorMessage = "Unable to present Google sign-in"
                showError = true
            }
            return
        }

        // 2) Prepare configuration (if not using Info.plist)
        let clientId = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String ?? ""
        let signInConfig = GIDConfiguration(clientID: clientId)
        // Make this the active configuration for the SDK
        GIDSignIn.sharedInstance.configuration = signInConfig

        do {
            // 3) Start sign-in flow (async)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presentingVC)

            // turn off loading indicator
            await MainActor.run { isLoading = false }

            // Extract the ID token (OpenID Connect) to send to your server
            guard let idToken = result.user.idToken?.tokenString else {
                await MainActor.run {
                    errorMessage = "Failed to retrieve Google ID token"
                    showError = true
                }
                return
            }

            // Send idToken to your server endpoint to verify + create/login user
            let ok = await authManager.registerOrLoginWithGoogle(idToken: idToken)
            await MainActor.run {
                if ok {
                    onContinue()
                } else {
                    errorMessage = "Server login failed for Google account"
                    showError = true
                }
            }
        } catch {
            // handle sign-in failure (user cancel, network, etc.)
            await MainActor.run {
                isLoading = false
                errorMessage = error.localizedDescription
                showError = true
            }
        }
    }
    
    func topPresentingViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first(where: { $0.isKeyWindow }),
              var top = window.rootViewController else { return nil }
        while let presented = top.presentedViewController { top = presented }
        return top
    }
}
