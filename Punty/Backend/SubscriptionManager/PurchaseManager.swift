//
//  PurchaseManager.swift
//  Punty
//
//  Created by Lorenzo Cerato on 18/09/25.
//

import Foundation
import SwiftUI
import StoreKit
import RevenueCat

@MainActor
class PurchaseManager: ObservableObject {
    static let shared = PurchaseManager()
    let productIds = ["punty_standard_monthly", "punty_standard_yearly", "punty_premium_monthly", "punty_premium_yearly"]
    
    @Published private(set) var products: [StoreProduct] = []
    @Published private(set) var packagesByProductId: [String: Package] = [:]
    private var offeringsLoaded = false

    // keep a published set of active product identifiers
    @Published private(set) var purchasedProductIDs: Set<String> = []

    // convenience published flag for UI
    @Published private(set) var creditsLeft: Int = 0
    @Published private(set) var planName: String = ""
    @Published private(set) var isLoadingCredits: Bool = false

    private var updates: Task<Void, Never>? = nil
    private var creditsTask: Task<Void, Never>? = nil
    
    // Server base URL - update to your real server if different
    private let serverBaseURL = "https://punty-server-ezyw.onrender.com"
    
    init() {
        self.updates = observeTransactionUpdates()
        Task {
            // Ensures cold-start purchases handled
            await self.updatePurchasedProducts()
            await self.fetchCreditsLeft()
        }
    }
    
    deinit {
        updates?.cancel()
        creditsTask?.cancel()
    }
    
    func loadProducts() async throws {
        guard !self.offeringsLoaded else { return }

        do {
            let offerings = try await Purchases.shared.offerings()
            self.products = []
            var map: [String: Package] = [:]

            // iterate all offerings and packages (dashboard-controlled)
            for (_, offering) in offerings.all {
                for package in offering.availablePackages {
                    let pid = package.storeProduct.productIdentifier
                    if productIds.contains(pid) {
                        self.products.append(package.storeProduct)
                        map[pid] = package
                    }
                }
            }

            // also try current offering (fast path)
            if let current = offerings.current {
                for package in current.availablePackages {
                    let pid = package.storeProduct.productIdentifier
                    if productIds.contains(pid), !self.products.contains(where: { $0.productIdentifier == pid }) {
                        self.products.append(package.storeProduct)
                        map[pid] = package
                    }
                }
            }

            self.packagesByProductId = map
            self.offeringsLoaded = true
            print("RevenueCat: loaded products: \(self.products.map { $0.productIdentifier })")
        } catch {
            print("RevenueCat: failed to load offerings:", error)
            throw error
        }
    }
    
    enum PurchaseManagerError: Error {
        case packageNotFound
        case userCancelled
    }
    
    //MARK: Purchase flow
    func purchase(productId: String) async throws {
        // ensure offerings/products are loaded
        if !offeringsLoaded {
            try? await loadProducts()
        }

        guard let package = packagesByProductId[productId] else {
            print("No package found for productId \(productId)")
            throw PurchaseManagerError.packageNotFound
        }

        // CRITICAL: Send user mapping BEFORE purchase
        print("Waiting 3 seconds for webhooks to process...")
        try await Task.sleep(for: .seconds(3))
        let appUserId = Purchases.shared.appUserID
        await sendRevenueCatAppUserIdToServer(appUserId: appUserId)

        // Now proceed with purchase
        await performRevenueCatPurchase(package: package)
    }
    
    // Add this method to your PurchaseManager class
    private func performRevenueCatPurchase(package: Package) async {
        do {
            print("Starting purchase for package: \(package.storeProduct.productIdentifier)")
            
            // call the async purchase API and use typed return
            let purchaseResult = try await Purchases.shared.purchase(package: package)

            // if user cancelled, nothing to do
            if purchaseResult.userCancelled {
                print("RevenueCat: user cancelled purchase")
                return
            }

            print("Purchase completed successfully!")
            print("Active subscriptions: \(purchaseResult.customerInfo.activeSubscriptions)")
            
            // Update local state from the CustomerInfo returned by purchase call
            await MainActor.run {
                self.purchasedProductIDs = Set(purchaseResult.customerInfo.activeSubscriptions)
            }

            // CRITICAL: Get the current appUserID and send to server
            let appUserId = Purchases.shared.appUserID
            print("IMMEDIATELY sending appUserId to server: \(appUserId)")
            print("Timestamp before server call: \(Date())")
            
            // Wait a moment for RevenueCat to process the purchase server-side
            try await Task.sleep(for: .seconds(2))
            
            await sendRevenueCatAppUserIdToServer(appUserId: appUserId)
            
            print("Timestamp after server call: \(Date())")
            print("Server mapping should now be established for appUserId: \(appUserId)")

            // Refresh credits after purchase
            await fetchCreditsLeft()

        } catch {
            print("RevenueCat purchase failed:", error)
        }
    }

    // Improved server communication method
    func sendRevenueCatAppUserIdToServer(appUserId: String) async {
        print("Starting server call to /iap/validate")
        print("Server URL: \(serverBaseURL)/iap/validate")
        print("AppUserId: \(appUserId)")
        print("ServerUserId: \(IdentityStore.getServerUserId() ?? "nil")")
        print("JWT Token: \(IdentityStore.getAuthJWT() != nil ? "present" : "missing")")
        
        guard let serverUrl = URL(string: "\(serverBaseURL)/iap/validate") else {
            print("Invalid server URL")
            return
        }

        var request = URLRequest(url: serverUrl)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30 // Add timeout

        // pass Authorization if we have a server JWT (preferred)
        if let jwt = IdentityStore.getAuthJWT() {
            request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
            print("Added Authorization header")
        } else {
            print("No JWT token available - using fallback method")
        }

        let body: [String: Any] = [
            "revenuecatAppUserId": appUserId,
            "userId": IdentityStore.getServerUserId() ?? NSNull()
        ]
        
        print("Request body: \(body)")

        request.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])

        do {
            print("Making HTTP request...")
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let http = response as? HTTPURLResponse {
                print("Server response status: \(http.statusCode)")
                
                if 200..<300 ~= http.statusCode {
                    if let json = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                        print("Server /iap/validate success response: \(json)")
                        
                        // Optionally update local state based on server response
                        if let plan = json["plan"] as? String,
                           let credits = json["credits"] as? Int {
                            print("Server confirmed plan: \(plan), credits: \(credits)")
                        }
                    } else {
                        let responseString = String(data: data, encoding: .utf8) ?? "<non-utf8>"
                        print("Server validated successfully (raw response): \(responseString)")
                    }
                } else {
                    let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8>"
                    print("Server /iap/validate failed - Status: \(http.statusCode)")
                    print("Error body: \(bodyStr)")
                    
                    // If server validation fails, you might want to retry or handle the error
                    if http.statusCode == 500 {
                        print("Server error - consider retrying validation later")
                    }
                }
            }
        } catch {
            print("Network error when posting revenuecatAppUserId: \(error)")
            print("Consider implementing retry logic for network failures")
        }
    }
    
    // MARK: - Send signed transaction to server
    // Note: userIdToSend is required so we don't re-read a possibly-non-UUID value from IdentityStore
    private func sendSignedTransactionToServer(signedTransactionJWS: String, appAccountToken: String?, userIdToSend: String) async {
        guard let serverUrl = URL(string: "\(serverBaseURL)/iap/validate") else {
            print("Invalid server URL")
            return
        }

        // optionally decode the JWS header for debug (only log first 200 chars)
        if let headerSegment = signedTransactionJWS.split(separator: ".").first {
            if let data = Data(base64URLEncoded: String(headerSegment)),
               let json = try? JSONSerialization.jsonObject(with: data, options: []) {
                print("JWS header (decoded):", json)
            } else {
                print("Could not decode JWS header or not allowed by runtime")
            }
        }

        var request = URLRequest(url: serverUrl)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let jwt = IdentityStore.getAuthJWT()
        var bodyDict: [String: Any] = [
            "signedTransactionJWS": signedTransactionJWS
        ]

        if let jwt = jwt {
            // authenticated path: set header, server will use auth user id
            request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        } else {
            // anonymous path: include fallback userId in body
            bodyDict["userId"] = userIdToSend
        }

        if let token = appAccountToken {
            bodyDict["appAccountToken"] = token
        }

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: bodyDict, options: [])
        } catch {
            print("Failed to encode request body:", error)
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                if 200..<300 ~= http.statusCode {
                    if let json = try? JSONSerialization.jsonObject(with: data, options: []) {
                        print("Server validation response:", json)
                    } else {
                        print("Server validation success (no JSON) status:", http.statusCode)
                    }
                } else {
                    // log server 500 body for debugging
                    let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8 body>"
                    print("Server validation failed, code:", http.statusCode, "body:", bodyStr)
                }
            } else {
                print("Unexpected response type from server")
            }
        } catch {
            print("Network error when sending signed transaction to server:", error)
        }
    }
    
    // MARK: - Credits update API
    @MainActor
    func addCredits(amount: Int) async {
        guard let url = URL(string: "\(serverBaseURL)/credits/add") else {
            print("addCredits: invalid URL")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let jwt = IdentityStore.getAuthJWT() {
            request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "userId": IdentityStore.getServerUserId() ?? NSNull(),
            "amount": amount
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                if 200..<300 ~= http.statusCode {
                    print("addCredits success: +\(amount)")
                    await fetchCreditsLeft()
                } else {
                    let bodyStr = String(data: data, encoding: .utf8) ?? "<nil>"
                    print("addCredits failed, status=\(http.statusCode), body=\(bodyStr)")
                }
            }
        } catch {
            print("addCredits network error: \(error)")
        }
    }

    
    func updatePurchasedProducts() async {
        do {
            // get latest customer info
            let customerInfo = try await Purchases.shared.customerInfo()
            await MainActor.run {
                self.purchasedProductIDs = Set(customerInfo.activeSubscriptions)

                // Set the plan name based on active subscriptions
                if self.purchasedProductIDs.contains("punty_standard_monthly") || self.purchasedProductIDs.contains("punty_standard_yearly") {
                    self.planName = "standard"
                } else if self.purchasedProductIDs.contains("punty_premium_monthly") || self.purchasedProductIDs.contains("punty_premium_yearly") {
                    self.planName = "premium"
                } else {
                    self.planName = "free"
                }

                print("RevenueCat: active subscriptions:", self.purchasedProductIDs)
            }
        } catch {
            print("RevenueCat: failed to fetch customerInfo:", error)
        }
    }
    
    // MARK: - Helpers (place inside PurchaseManager, at class scope)

    private func looksLikeInternalUuid(_ s: String) -> Bool {
        // Adjust this if your server ids have a different shape
        return s.contains("-") && s.count >= 8
    }

    private func buildCreditsRequest(creditsURL: URL, jwt: String?, fallbackServerUserId: String?) -> URLRequest? {
        if let jwt = jwt {
            var r = URLRequest(url: creditsURL)
            r.httpMethod = "GET"
            r.setValue("application/json", forHTTPHeaderField: "Accept")
            r.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
            r.timeoutInterval = 30
            r.cachePolicy = .reloadIgnoringLocalCacheData
            return r
        } else if let serverId = fallbackServerUserId, looksLikeInternalUuid(serverId) {
            var components = URLComponents(url: creditsURL, resolvingAgainstBaseURL: false)
            components?.queryItems = [URLQueryItem(name: "userId", value: serverId)]
            guard let urlWithQuery = components?.url else { return nil }
            var r = URLRequest(url: urlWithQuery)
            r.httpMethod = "GET"
            r.setValue("application/json", forHTTPHeaderField: "Accept")
            r.timeoutInterval = 30
            r.cachePolicy = .reloadIgnoringLocalCacheData
            return r
        } else {
            // No safe request to build (prevents sending RC appUserID incorrectly)
            return nil
        }
    }
    
    @MainActor
    func fetchCreditsLeft() async {
        // Cancel any existing credits task to prevent multiple concurrent requests
        creditsTask?.cancel()

        creditsTask = Task { [weak self] in
            guard let self = self else { return }
            self.isLoadingCredits = true

            // Debounce rapid calls
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else {
                self.isLoadingCredits = false
                return
            }

            guard let creditsURL = URL(string: "\(self.serverBaseURL)/credits/status") else {
                print("fetchCreditsLeft: invalid serverBaseURL")
                self.isLoadingCredits = false
                return
            }

            let jwt = IdentityStore.getAuthJWT()
            var fallbackServerUserId = IdentityStore.getServerUserId()
            let rcAppUserId = Purchases.shared.appUserID

            print("fetchCreditsLeft debug -> JWT present: \(jwt != nil), fallbackServerUserId: \(fallbackServerUserId ?? "nil"), rcAppUserId: \(rcAppUserId)")

            let maxAttempts = 3
            var attempt = 0
            var lastError: Error? = nil
            var succeeded = false

            while attempt < maxAttempts && !Task.isCancelled && !succeeded {
                attempt += 1

                // Build a safe request: preferring JWT, otherwise only using a canonical server id
                guard let request = buildCreditsRequest(creditsURL: creditsURL, jwt: jwt, fallbackServerUserId: fallbackServerUserId) else {
                    // If we can't build a safe request (likely because fallback looks like a RevenueCat id),
                    // try to repair mapping by sending the RevenueCat appUserId to the server (if available),
                    // then retry after a short backoff.
                    print("fetchCreditsLeft -> cannot build safe request (no JWT and fallback not canonical). Attempting mapping repair (attempt \(attempt)).")
                    if !rcAppUserId.isEmpty {
                        await sendRevenueCatAppUserIdToServer(appUserId: rcAppUserId)
                    } else {
                        print("fetchCreditsLeft -> no rcAppUserId available; aborting fetch to avoid creating default subscription.")
                        self.isLoadingCredits = false
                        return
                    }

                    // small backoff & re-evaluate fallback (server might now return a canonical server id to IdentityStore)
                    try? await Task.sleep(for: .milliseconds(250 * attempt))
                    guard !Task.isCancelled else {
                        self.isLoadingCredits = false
                        return
                    }
                    // refresh fallbackServerUserId and jwt for next attempt
                    fallbackServerUserId = IdentityStore.getServerUserId()
                    continue
                }

                do {
                    guard !Task.isCancelled else {
                        self.isLoadingCredits = false
                        return
                    }

                    print("fetchCreditsLeft -> making HTTP request (attempt \(attempt)): \(request.url?.absoluteString ?? "<nil>")")
                    let (data, response) = try await URLSession.shared.data(for: request)

                    guard !Task.isCancelled else {
                        self.isLoadingCredits = false
                        return
                    }

                    if let http = response as? HTTPURLResponse {
                        print("fetchCreditsLeft -> response status: \(http.statusCode) (attempt \(attempt))")

                        if 200..<300 ~= http.statusCode {
                            if let json = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                               let subscriptionData = json["subscription"] as? [String: Any],
                               let creditsRemaining = subscriptionData["creditsRemaining"] as? Int,
                               let plan = subscriptionData["plan"] as? String {
                                self.creditsLeft = creditsRemaining
                                self.planName = plan.lowercased()
                                self.isLoadingCredits = false
                                print("fetchCreditsLeft -> success: credits=\(creditsRemaining), plan=\(plan)")
                                succeeded = true
                                break
                            } else {
                                print("fetchCreditsLeft -> invalid response format from credits API (attempt \(attempt))")
                                lastError = NSError(domain: "FetchCredits", code: 0, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON format"])
                            }
                        } else if http.statusCode == 404 {
                            print("fetchCreditsLeft -> server returned 404 (user_not_found). Will attempt mapping repair (attempt \(attempt)).")
                            lastError = NSError(domain: "FetchCredits", code: 404, userInfo: [NSLocalizedDescriptionKey: "user_not_found"])
                        } else {
                            let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8>"
                            print("fetchCreditsLeft -> server returned error \(http.statusCode): \(bodyStr)")
                            lastError = NSError(domain: "FetchCredits", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: bodyStr])
                        }
                    } else {
                        print("fetchCreditsLeft -> unexpected response type (attempt \(attempt))")
                        lastError = NSError(domain: "FetchCredits", code: 0, userInfo: nil)
                    }
                } catch {
                    if Task.isCancelled {
                        print("fetchCreditsLeft -> cancelled")
                        self.isLoadingCredits = false
                        return
                    } else {
                        print("fetchCreditsLeft -> network error: \(error) (attempt \(attempt))")
                        lastError = error
                    }
                }

                // Backoff before next attempt if not succeeded
                if !succeeded {
                    try? await Task.sleep(for: .milliseconds(200 * attempt))
                }
            }

            if !succeeded {
                if let err = lastError {
                    print("fetchCreditsLeft -> final failure after attempts: \(err.localizedDescription)")
                } else {
                    print("fetchCreditsLeft -> final failure after attempts: unknown reason")
                }
                self.isLoadingCredits = false
            }
        }

        // Await completion (catches cancellation)
        do {
            try await creditsTask?.value
        } catch {
            // Task was cancelled or failed; state handled above
        }
    }


    
    func observeTransactionUpdates() -> Task<Void, Never> {
        Task(priority: .background) { [unowned self] in
            for await customerInfo in Purchases.shared.customerInfoStream {
                await MainActor.run {
                    self.purchasedProductIDs = Set(customerInfo.activeSubscriptions)
                    print("RevenueCat: customerInfo update observed (activeSubscriptions):", self.purchasedProductIDs)
                }
                
                // Refresh credits when transaction updates are observed
                await fetchCreditsLeft()
            }
        }
    }
}

extension Data {
    init?(base64URLEncoded input: String) {
        var s = input
        s = s.replacingOccurrences(of: "-", with: "+")
        s = s.replacingOccurrences(of: "_", with: "/")
        let padding = (4 - s.count % 4) % 4
        s += String(repeating: "=", count: padding)
        self.init(base64Encoded: s)
    }
}
