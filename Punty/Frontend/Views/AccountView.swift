//
//  AccountView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 21/09/25.
//

import SwiftUI
import RevenueCat
import RevenueCatUI
import UIKit

struct GiftWeek: Identifiable {
    let id: Int
}

struct AccountView: View {
    @EnvironmentObject private var purchaseManager: PurchaseManager
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var streakManager: StreakManager
    @Environment(\.requestReview) private var requestReview

    @State private var selectedOffering: RevenueCat.Offering? = nil
    @State private var showingPaywall = false
    @State private var showingBundlePaywall = false

    // Delete account states
    @State private var showDeleteConfirm = false
    @State private var isDeleting = false
    @State private var showDeleteError = false
    @State private var deleteErrorMessage = ""
    
    // Gift sheet
    @State private var selectedGiftWeek: GiftWeek? = nil
    
    // Account-only category sheet
    @State private var showingCategoryEditor = false
    @State private var showingNotificationOnboarding = false
    
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        ScrollView {
            HStack {
                Spacer()
                Text("Account e Impostazioni")
                    .fontWeight(.semibold)
                Spacer()
            }
            .padding(.vertical)
            .padding(.top)
            
            // Calculate hours and minutes from credits
            let hours = purchaseManager.creditsLeft / 60
            let minutes = purchaseManager.creditsLeft % 60
            
            Text("\(hours)h \(minutes)m")
                .fontWeight(.semibold)
                .font(.largeTitle)
                .padding(.top, 12)
            
            Text("Tempo di registrazione rimasto")
                .font(.system(size: 12))
                .fontWeight(.semibold)
                .opacity(0.3)
                .padding(.bottom, 6)
            
            VStack(spacing: 24) {
                //First button row
                /*
                HStack(spacing: 16) {
                    Button {
                        loadOffering(withId: "hour_bundles")
                        showingBundlePaywall = true
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "hourglass.badge.plus")
                                .frame(height: 32)
                                .font(.system(size: 22))
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            
                            Text("Compra ore")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(hex: "646464"))
                                .fontWeight(.semibold)
                        }
                        .frame(width: 95, height: 90)
                        .background {
                            RoundedRectangle(cornerRadius: 24)
                                .pillowMaterial(border: 1)
                        }
                    }
                    
                    Button {
                        
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "bell")
                                .frame(height: 32)
                                .font(.system(size: 22))
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            
                            Text("Notifiche")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(hex: "646464"))
                                .fontWeight(.semibold)
                        }
                        .frame(width: 95, height: 90)
                        .background {
                            RoundedRectangle(cornerRadius: 24)
                                .pillowMaterial(border: 1)
                        }
                    }
                    
                    Button {
                        
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "person.crop.circle.badge.plus")
                                .frame(height: 32)
                                .font(.system(size: 22))
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            
                            Text("Invita amici")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(hex: "646464"))
                                .fontWeight(.semibold)
                        }
                        .frame(width: 95, height: 90)
                        .background {
                            RoundedRectangle(cornerRadius: 24)
                                .pillowMaterial(border: 1)
                        }
                    }
                }
                .padding(.top, 24)
                 */
                
                //Pro button
                Button {
                    loadOffering(withId: "paywall_v3")
                    showingPaywall = true
                } label: {
                    HStack {
                        Image(systemName: "sparkle")
                            .font(.title)
                            .foregroundStyle(.white)
                            .padding(.trailing, 4)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Punty Pro")
                                .font(.title2)
                                .fontWeight(.semibold)
                            
                            Text("Ottieni il massimo,\nacquista un abbonamento.")
                                .font(.caption)
                                .fontWeight(.medium)
                                .opacity(0.6)
                                .lineSpacing(-10)
                                .multilineTextAlignment(.leading)
                        }
                        .foregroundStyle(.white)
                        
                        Spacer()
                        
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.circle.fill")
                            Text("Migliora")
                                .fontWeight(.medium)
                        }
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .padding(12)
                        .background {
                            Capsule()
                                .fill(.white.opacity(0.3))
                                .overlay {
                                    Capsule()
                                        .stroke(.white.opacity(0.4))
                                }
                        }
                    }
                    .padding(22)
                    .background {
                        RoundedRectangle(cornerRadius: 24)
                            .skyMaterial(mist: 12)
                    }
                    .padding(.top)
                }
                
                //Week streak
                VStack(spacing: 20) {
                    HStack(alignment: .center, spacing: 16) {
                        //Badge
                        HStack(spacing: 2) {
                            Image(systemName: "laurel.leading")
                                .font(.system(size: 24))
                                .fontWeight(.black)
                            
                            Text("\(streakManager.currentStreak)")
                                .font(.system(size: 28))
                                .fontWeight(.semibold)
                            
                            Image(systemName: "laurel.trailing")
                                .font(.system(size: 24))
                                .fontWeight(.black)
                        }
                        .foregroundStyle(.black)
                        .opacity(0.5)
                        .padding(.vertical, 16)
                        .padding(.horizontal, 12)
                        .background {
                            Capsule()
                                .goldenMaterial(border: 4)
                        }
                        .opacity(streakManager.currentStreak == 0 ? 0.5 : 1)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            let st = streakManager.currentStreak
                            Text("\(st) " + (st == 1 ? "Settimana" : "Settimane"))
                                .font(.title2)
                                .fontWeight(.semibold)
                            
                            if st == 0 {
                                Text("Registra una lezione di almeno 10m per iniziare la streak!")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .opacity(0.3)
                                    .lineSpacing(-10)
                                    .multilineTextAlignment(.leading)
                            } else {
                                Text("Ottima streak! Continua così per ottenere dei premi.")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .opacity(0.3)
                                    .lineSpacing(-10)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 22)
                    
                    //Scroll list
                    ZStack {
                        // compute once for readability
                        let x = streakManager.currentStreak
                        let total = max(x + 20, 20) // still show at least 20 entries

                        ScrollViewReader { proxy in
                            ScrollView(.horizontal) {
                                HStack(spacing: 12) {
                                    ForEach(1...total, id: \.self) { week in
                                        if week <= x {
                                            WeekBadge(week: week, type: .gold)
                                                .id(week)
                                        } else {
                                            if week % 4 == 0 {
                                                WeekBadge(week: week, type: .gift) {
                                                    selectedGiftWeek = GiftWeek(id: week)
                                                }
                                                .id(week)
                                            } else {
                                                WeekBadge(week: week, type: .gray)
                                                    .id(week)
                                            }
                                        }
                                    }
                                }
                                .frame(height: 42)
                                .padding(.horizontal, 22)
                            }
                            .scrollIndicators(.hidden)
                            .onAppear {
                                if x > 0 {
                                    let target = x - 1
                                    DispatchQueue.main.async {
                                        proxy.scrollTo(target, anchor: .leading)
                                    }
                                }
                            }
                        }

                        // Fog overlays (keep as-is)
                        HStack {
                            Rectangle()
                                .fill(
                                    LinearGradient(colors: [.pillowBackground, .pillowBackground.opacity(0)], startPoint: .leading, endPoint: .trailing)
                                )
                                .frame(width: 30)
                                .frame(maxHeight: .infinity)

                            Spacer()

                            Rectangle()
                                .fill(
                                    LinearGradient(colors: [.pillowBackground, .pillowBackground.opacity(0)], startPoint: .trailing, endPoint: .leading)
                                )
                                .frame(width: 30)
                                .frame(maxHeight: .infinity)
                        }
                        .allowsHitTesting(false)
                    }
                    .frame(height: 32)
                    .padding(.top, 8)
                }
                .padding(.vertical, 22)
                .background {
                    RoundedRectangle(cornerRadius: 24)
                        .pillowMaterial(border: 1)
                }
                
                //Settings
                VStack(spacing: 16) {
                    Button {
                        showingCategoryEditor = true
                    } label: {
                        HStack {
                            Image(systemName: "pin")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Modifica categorie")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button {
                        requestReview()
                    } label: {
                        HStack {
                            Image(systemName: "star")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Recensisci la App")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button {
                        showingNotificationOnboarding = true
                    } label: {
                        HStack {
                            Image(systemName: "bell")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Gestisci notifiche")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button {
                        Task {
                            CoreDataManager.shared.clearWelcomeNoteSavedFlag()
                            await CoreDataManager.shared.createWelcomeNoteIfNeeded(force: true)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "hand.wave")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Ripristina nota di benvenuto")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button {
                        guard let url = URL(string: "https://www.termsfeed.com/live/24c169ca-2871-4728-b06b-6371b32dbd65") else { return }
                        openURL(url)
                    } label: {
                        HStack {
                            Image(systemName: "lock.shield")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Privacy Policy")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button {
                        guard let url = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") else { return }
                        openURL(url)
                    } label: {
                        HStack {
                            Image(systemName: "signature")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Termini e Condizioni")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button {
                        authManager.signOut()
                    } label: {
                        HStack {
                            Image(systemName: "iphone.and.arrow.right.outward")
                                .frame(width: 32)
                                .foregroundStyle(Color(hex: "B6B6B6"))
                            Text("Log Out")
                                .foregroundStyle(Color(hex: "646464"))
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .frame(width: UIScreen.main.bounds.width * 0.8)
                    
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        HStack {
                            Image(systemName: "trash")
                                .frame(width: 32)
                                .foregroundStyle(.red.opacity(0.6))
                            if isDeleting {
                                ProgressView()
                                    .scaleEffect(0.9)
                                    .foregroundStyle(.red.opacity(0.8))
                                Text("Eliminazione in corso…")
                                    .font(.system(size: 14))
                                    .opacity(0.8)
                                    .foregroundStyle(.red.opacity(0.8))
                            } else {
                                Text("Elimina Account")
                                    .foregroundStyle(.red.opacity(0.8))
                            }
                            Spacer(minLength: 0)
                        }
                        .fontWeight(.semibold)
                        .padding(.horizontal)
                    }
                    .disabled(isDeleting)
                }
                .padding(.vertical, 22)
                .background {
                    RoundedRectangle(cornerRadius: 24)
                        .pillowMaterial(border: 1)
                }
            }
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal)
        .background(Color(hex: "F4F4F4"))
        .sheet(isPresented: $showingPaywall) {
            Group {
                if let offering = selectedOffering {
                    PaywallView(offering: offering)
                        .presentationCornerRadius(42)
                } else {
                    ProgressView()
                        .presentationCornerRadius(42)
                        .task {
                            loadOffering(withId: "paywall_v3")
                        }
                }
            }
        }
        .sheet(isPresented: $showingBundlePaywall) {
            Group {
                if let offering = selectedOffering {
                    PaywallView(offering: offering)
                        .presentationCornerRadius(42)
                } else {
                    ProgressView()
                        .presentationCornerRadius(42)
                        .task {
                            loadOffering(withId: "hour_bundles")
                        }
                }
            }
        }
        .sheet(item: $selectedGiftWeek) { giftWeek in
            GiftAccountStreakView(weeks: giftWeek.id)
                .presentationDetents([.medium])
                .presentationCornerRadius(42)
        }
        .sheet(isPresented: $showingCategoryEditor) {
            CategoryEditorSheet()
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(42)
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showingNotificationOnboarding) {
            // same config used in OnboardingFlow.notificationOnboardingView
            let config = NotificationOnboardingConfig(
                title: "Attiva le notifiche",
                content: "Ti avviseremo quando i tuoi appunti saranno pronti e ti avvertiremo se la registrazione si interrompe.",
                notifications: [
                    (title: "Registrazione interrotta!", content: "Apri l'app per non perdere nulla."),
                    (title: "Gli appunti sono pronti!", content: "Apri l'app per visualizzarli.")
                ],
                notificationTime: "Adesso",
                primaryButtonTitle: "Attiva notifiche",
                primaryButtonTitleAuthorized: "Notifiche già attive!",
                primaryButtonTitleDenied: "Vai a impostazioni",
                secondaryButtonTitle: "Più tardi"
            )

            NotificationOnboarding(config: config) {
                // same small logo used in onboarding
                Image("SmallLogo")
                    .resizable()
                    .foregroundStyle(.background)
                    .frame(width: 20, height: 20)
                    .padding(10)
                    .background(.primary)
                    .clipShape(.rect(cornerRadius: 12))
            } onPermissionChanged: { isApproved in
                print("Account -> Notification permission changed: \(isApproved)")
                // optionally react to permission change in AccountView here
            } onPrimaryButtonTap: {
                // primary tapped — close the sheet (OnboardingFlow would continue the flow;
                // here we simply dismiss the sheet)
                showingNotificationOnboarding = false
            } onSecondaryButtonTap: {
                // user chose "Più tardi" — simply dismiss
                showingNotificationOnboarding = false
            }
            .presentationDetents([.large])
            .presentationCornerRadius(42)
            .presentationDragIndicator(.hidden)
        }
        .alert("Elimina account", isPresented: $showDeleteConfirm) {
            Button("Elimina", role: .destructive) {
                Task {
                    await performDelete()
                }
            }
            Button("Annulla", role: .cancel) { }
        } message: {
            Text("Sei sicuro? L'eliminazione è definitiva e tutti i dati associati all'account saranno rimossi dal server.")
        }
        .alert("Errore", isPresented: $showDeleteError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteErrorMessage)
        }
        .onAppear {
            debugOfferingsPrint()
            Task {
                await purchaseManager.fetchCreditsLeft()
            }
        }
    }
    
    @MainActor
    func debugOfferingsPrint() {
        // Metti questo PRIMA di Purchases.configure se possibile durante il debug
        Purchases.logLevel = .debug

        Purchases.shared.getOfferings { maybeOfferings, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("🔴 getOfferings error:", error.localizedDescription)
                    return
                }
                guard let offerings = maybeOfferings else {
                    print("🔴 getOfferings returned nil offerings")
                    return
                }

                // current (identifier potrebbe essere Optional a seconda della versione)
                if let current = offerings.current {
                    print("✅ offerings.current identifier: \(current.identifier)")
                } else {
                    print("ℹ️ offerings.current is nil")
                }

                // offerings.all è NON opzionale in molte versioni dell'SDK -> usa semplicemente let
                let all = offerings.all
                let keys = Array(all.keys)
                print("🧾 Offerings keys found on client: \(keys)")
            }
        }
    }

    
    @MainActor
    private func performDelete() async {
        isDeleting = true
        defer { isDeleting = false }

        do {
            try await authManager.deleteAccount()
        } catch {
            deleteErrorMessage = error.localizedDescription
            showDeleteError = true
        }
    }
    
    func loadOffering(withId id: String) {
        // closure style per compatibilità con diverse versioni SDK
        Purchases.shared.getOfferings { maybeOfferings, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("Errore loading offerings: \(error.localizedDescription)")
                    return
                }
                guard let offerings = maybeOfferings else {
                    print("Nessun offerings restituito")
                    return
                }
                // cerca l'offering con l'identificatore che hai creato sul dashboard
                if let off = offerings.offering(identifier: id) ?? offerings[id] {
                    self.selectedOffering = off
                } else {
                    print("Offering '\(id)' non trovato nel set di offerings.")
                }
            }
        }
    }
}

enum BadgeType {
    case gold
    case gray
    case gift
}

struct WeekBadge: View {
    var week: Int
    var type: BadgeType
    var action: (() -> Void)? = nil
    
    var body: some View {
        Button {
            action?()
        } label: {
            if type == .gift {
                Image(systemName: "gift")
            } else {
                Text("\(week)")
            }
        }
        .font(.system(size: 14))
        .fontWeight(.semibold)
        .foregroundColor(textColor)
        .frame(width: 32, height: 32)
        .padding(type == .gift ? 1 : 0)
        .background {
            switch type {
            case .gold:
                Circle()
                    .goldenMaterial(border: 3, shadow: false)
            case .gray:
                Circle()
                    .fill(Color(hex: "ebebeb"))
                    .overlay(
                        Circle()
                            .stroke(Color(hex: "ebebeb"), lineWidth: 3)
                    )
            case .gift:
                Circle()
                    .skyMaterial(mist: 2)
            }
        }
    }
    
    private var textColor: Color {
        switch type {
        case .gold:
            return .black.opacity(0.5)
        case .gray:
            return .black.opacity(0.25)
        case .gift:
            return .white
        }
    }
}
