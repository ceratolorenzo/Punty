//
//  AuthManager.swift
//  Punty
//
//  Created by Lorenzo Cerato on 20/09/25.
//  Updated to call RevenueCat logIn/logOut and notify server about appUserId.
//

import Foundation
import AuthenticationServices
import SwiftUI
import GoogleSignIn
import Combine
import RevenueCat

@MainActor
final class AuthManager: NSObject, ObservableObject {
    static let shared = AuthManager()
    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleIdentityStoreChange),
                                               name: IdentityStore.authDidChangeNotification,
                                               object: nil)

        Task { @MainActor in
            self.isSignedIn = IdentityStore.getAuthJWT() != nil
            self.serverUserId = IdentityStore.getServerUserId()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: IdentityStore.authDidChangeNotification, object: nil)
    }

    @objc private func handleIdentityStoreChange() {
        Task { @MainActor in
            self.isSignedIn = IdentityStore.getAuthJWT() != nil
            self.serverUserId = IdentityStore.getServerUserId()
        }
    }

    @Published var isSignedIn: Bool = (IdentityStore.getAuthJWT() != nil)
    @Published var serverUserId: String? = IdentityStore.getServerUserId()

    // MARK: - Sign in with Apple: call this from SwiftUI button
    func signInWithApple() {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [] // we only need stable user id for server mapping

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }

    // MARK: - Google
    func registerOrLoginWithGoogle(idToken: String) async -> Bool {
        guard let url = URL(string: "https://punty-server-ezyw.onrender.com/auth/google") else {
            print("Invalid server URL")
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["idToken": idToken]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                print("auth/google failed, status: \((response as? HTTPURLResponse)?.statusCode ?? -1), body: \(String(data: data, encoding: .utf8) ?? "<no body>")")
                return false
            }
            if let decoded = try? JSONSerialization.jsonObject(with: data, options: []) as? [String:String],
               let token = decoded["token"], let userId = decoded["userId"] {
                // Persist JWT + serverUserId
                IdentityStore.saveAuth(jwt: token, serverUserId: userId)
                
                Task {
                    do {
                        let (customerInfo, created) = try await Purchases.shared.logIn(userId)
                        // confirm
                        let rcId = Purchases.shared.appUserID
                        print("logIn returned created=\(created), appUserID=\(rcId)")
                        if rcId != userId {
                            print("WARNING: RevenueCat appUserID != server userId — won't send mapping until it matches.")
                            // optionally: still send but include server userId explicitly in body (see client change #2)
                        } else {
                            // OK: rcId == server userId
                            await PurchaseManager.shared.sendRevenueCatAppUserIdToServer(appUserId: rcId)
                        }
                    } catch {
                        print("RevenueCat logIn error:", error)
                    }
                }

                // update in-memory state
                self.isSignedIn = true
                self.serverUserId = userId
                print("Saved server JWT + userId (Google)")
                return true
            } else {
                print("Unexpected response from auth/google:", String(data: data, encoding: .utf8) ?? "<non-utf8>")
                return false
            }
        } catch {
            print("Network error during registerOrLoginWithGoogle:", error)
            return false
        }
    }

    // MARK: - Apple
    func registerOrLoginWithApple(identityToken: String) async -> Bool {
        guard let url = URL(string: "https://punty-server-ezyw.onrender.com/auth/apple") else {
            print("Invalid server URL")
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = ["identityToken": identityToken]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                print("auth/apple failed, status: \((response as? HTTPURLResponse)?.statusCode ?? -1), body: \(String(data: data, encoding: .utf8) ?? "<no body>")")
                return false
            }
            if let decoded = try? JSONSerialization.jsonObject(with: data, options: []) as? [String:String],
               let token = decoded["token"], let userId = decoded["userId"] {

                // Persist JWT + serverUserId
                IdentityStore.saveAuth(jwt: token, serverUserId: userId)

                // Identify / logIn RevenueCat with server user id
                Purchases.shared.logIn(userId) { customerInfo, created, error in
                    if let err = error {
                        print("RevenueCat logIn failed: \(err.localizedDescription)")
                    } else {
                        let rcId = Purchases.shared.appUserID
                        print("RevenueCat logIn succeeded (created=\(created)) -> appUserID set to \(rcId)")
                        Task {
                            await PurchaseManager.shared.sendRevenueCatAppUserIdToServer(appUserId: rcId)
                        }
                    }
                }

                self.isSignedIn = true
                self.serverUserId = userId
                print("Saved server JWT + userId (Apple)")
                return true
            } else {
                print("Unexpected response from auth/apple:", String(data: data, encoding: .utf8) ?? "<non-utf8>")
                return false
            }
        } catch {
            print("Network error during registerOrLoginWithApple:", error)
            return false
        }
    }

    // MARK: - Sign out
    func signOut() {
        // 1) Sign out Google SDK local state (clears Keychain user record)
        GIDSignIn.sharedInstance.signOut()

        // 2) Optionally revoke / disconnect (force full re-consent and remove server-side grant).
        GIDSignIn.sharedInstance.disconnect { error in
            if let err = error {
                print("Google disconnect error (non-fatal):", err.localizedDescription)
            } else {
                print("Google disconnected (revoked tokens)")
            }
        }

        // 3) Log out RevenueCat to reset the device to an anonymous appUserID
        Task {
            do {
                _ = try await Purchases.shared.logOut()
                print("RevenueCat logged out — anonymous appUserID reset")
            } catch {
                print("RevenueCat logout failed:", error)
            }
        }

        // 4) Clear local identity
        IdentityStore.clearAuthJWT()
        IdentityStore.clearServerUserId()
        DispatchQueue.main.async {
            self.isSignedIn = false
            self.serverUserId = nil
        }
    }

    // Delete account as before (no changes)
    func deleteAccount() async throws {
        guard let jwt = IdentityStore.getAuthJWT() else {
            throw NSError(domain: "AuthManager", code: 401, userInfo: [NSLocalizedDescriptionKey: "Utente non autenticato"])
        }

        guard let url = URL(string: "https://punty-server-ezyw.onrender.com/auth/delete") else {
            throw NSError(domain: "AuthManager", code: 0, userInfo: [NSLocalizedDescriptionKey: "URL server non valido"])
        }

        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 30

        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw NSError(domain: "AuthManager", code: 0, userInfo: [NSLocalizedDescriptionKey: "Risposta server non valida"])
            }

            if 200..<300 ~= http.statusCode {
                DispatchQueue.main.async {
                    UserDefaults.standard.set(false, forKey: "onboardingCompleted")
                    self.signOut()
                }
                return
            } else {
                throw NSError(domain: "AuthManager", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Server error (\(http.statusCode))"])
            }
        } catch {
            throw error
        }
    }

    // Optional: helper to return current server user id
    func getServerUserId() -> String? {
        return IdentityStore.getServerUserId()
    }
}


// MARK: - ASAuthorizationControllerDelegate
extension AuthManager: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let ns = error as NSError
        print("Sign in with Apple failed: \(error.localizedDescription) (domain: \(ns.domain), code: \(ns.code))")
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        switch authorization.credential {
        case let appleIDCredential as ASAuthorizationAppleIDCredential:
            if let tokenData = appleIDCredential.identityToken,
               let tokenString = String(data: tokenData, encoding: .utf8) {
                Task {
                    let ok = await self.registerOrLoginWithApple(identityToken: tokenString)
                    if !ok {
                        print("Server login failed for Apple identity token")
                    } else {
                        print("Server login succeeded for Apple identity token")
                    }
                }
            } else {
                print("No Apple identityToken available.")
            }
        default:
            break
        }
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding
extension AuthManager: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = scene.windows.first(where: { $0.isKeyWindow }) {
            return window
        }
        return UIWindow()
    }
}
