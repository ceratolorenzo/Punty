//
//  NotificationOnboarding.swift
//  Punty
//
//  Created by Lorenzo Cerato on 12/09/25.
//

import Foundation
import SwiftUI
import UserNotifications

struct NotificationOnboardingConfig {
    var title: String
    var content: String
    
    var notifications: [(title: String, content: String)]
    var notificationTime: String
    
    var primaryButtonTitle: String
    var primaryButtonTitleAuthorized: String
    var primaryButtonTitleDenied: String
    var secondaryButtonTitle: String
}

struct NotificationOnboarding<NotificationLogo: View>: View {
    var config: NotificationOnboardingConfig
    @ViewBuilder var notificationLogo: NotificationLogo
    var onPermissionChanged: (_ isApproved: Bool) -> ()
    var onPrimaryButtonTap: () -> ()
    var onSecondaryButtonTap: () -> ()
    
    @State private var animateNotification: Bool = false
    @State private var currentNotificationIndex: Int = 0
    @State private var loopContinues: Bool = true
    @State private var askPermission: Bool = false
    @State private var authorization: UNAuthorizationStatus = .notDetermined
    @Environment(\.openURL) private var openURL
    
    @State private var titleProgress: CGFloat = 0
    @State private var descriptionProgress: CGFloat = 0
    
    @State private var currentTime: String = DateFormatter.localizedString(
        from: Date(),
        dateStyle: .none,
        timeStyle: .short
    )
    
    let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ZStack {
            //Animated notification
            VStack(spacing: 0) {
                iPhonePreview()
                    .padding(.top)
                
                VStack(spacing: 20) {
                    Text(config.title)
                        .textRenderer(TitleTextRenderer(progress: titleProgress))
                        .font(.largeTitle)
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.center)
                    
                    Text(config.content)
                        .multilineTextAlignment(.center)
                        .fontWeight(.semibold)
                        .font(.system(size: 14))
                        .frame(width: min(UIScreen.main.bounds.width * 0.9, 340))
                        .opacity(descriptionProgress)
                    
                    Spacer(minLength: 0)
                    
                    Button {
                        if authorization == .authorized {
                            onPrimaryButtonTap()
                        } else if authorization == .denied {
                            if let settingsURL = URL(string: UIApplication.openNotificationSettingsURLString) {
                                openURL(settingsURL)
                            }
                        } else {
                            askNotificationPermission()
                        }
                    } label: {
                        Text(authorization == .authorized ? config.primaryButtonTitleAuthorized :
                                authorization == .denied ? config.primaryButtonTitleDenied :
                                config.primaryButtonTitle)
                            .foregroundStyle(.white)
                            .fontWeight(.medium)
                            .frame(height: 54)
                            .frame(maxWidth: .infinity)
                            .background {
                                Capsule()
                                    .fill(.black)
                            }
                            .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
                    }
                    
                    if authorization != .authorized {
                        Button {
                            onSecondaryButtonTap()
                        } label: {
                            Text(config.secondaryButtonTitle)
                                .foregroundStyle(.black)
                                .fontWeight(.medium)
                        }
                    }
                }
                .padding(.bottom)
            }
        }
        .padding(.horizontal)
        .onDisappear { loopContinues = false }
        .task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            let authorization = settings.authorizationStatus
            self.authorization = authorization
            
            if authorization == .authorized {
                onPermissionChanged(true)
            }
            
            if authorization == .denied {
                onPermissionChanged(false)
            }
            
            withAnimation(.smooth(duration: 2)) {
                titleProgress = 1
            }
            
            withAnimation(.smooth(duration: 1).delay(0.2)) {
                descriptionProgress = 0.3
            }
        }
    }
    
    @ViewBuilder
    private func iPhonePreview() -> some View {
        GeometryReader {
            let size = $0.size
            let scale = min(size.height / 340, 1)
            let width: CGFloat = 320
            let cornerRadius: CGFloat = 30
            
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.black.opacity(0.05))
                
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(.black.opacity(0.1), lineWidth: 1.5)
                
                //Mock Widgets & App's
                VStack(spacing: 15) {
                    HStack(spacing: 15) {
                        RoundedRectangle(cornerRadius: 20)
                        RoundedRectangle(cornerRadius: 20)
                    }
                    .frame(height: 130)
                    
                    
                    LazyVGrid(columns: Array(repeating: GridItem(spacing: 15), count: 4), spacing: 15) {
                        ForEach(1...12, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 10)
                                .frame(height: 55)
                        }
                    }
                }
                .padding()
                .padding(.top, 22)
                .foregroundStyle(.black.opacity(0.1))
                
                //Status Bar
                HStack(spacing: 4) {
                    Text(currentTime)
                        .fontWeight(.semibold)
                    
                    Spacer()
                    
                    Image(systemName: "cellularbars")
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                }
                .font(.caption2)
                .padding(.horizontal, 20)
                .padding(.top, 15)
                
                NotificationView()
            }
            .frame(width: width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .mask {
                LinearGradient(stops: [
                    .init(color: .white, location: 0.2),
                    .init(color: .clear, location: 0.9)
                ], startPoint: .top, endPoint: .bottom)
                .padding(-1)
            }
            .scaleEffect(scale, anchor: .top)
        }
    }
    
    @ViewBuilder
    private func NotificationView() -> some View {
        HStack(alignment: .center, spacing: 8) {
            notificationLogo
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top) {
                    Text(config.notifications[currentNotificationIndex].title)
                        .font(.system(size: 14))
                        .fontWeight(.medium)
                        .lineLimit(1)
                    
                    Spacer(minLength: 0)
                    
                    Text(config.notificationTime)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(.gray)
                }
                
                Text(config.notifications[currentNotificationIndex].content)
                    .font(.system(size: 11))
                    .fontWeight(.medium)
                    .foregroundStyle(.gray)
                    .lineLimit(2)
            }
        }
        .padding(12)
        .background(.background)
        .clipShape(.rect(cornerRadius: 20))
        .shadow(color: .gray.opacity(0.2), radius: 8)
        .padding(.horizontal, 12)
        .padding(.top, 36)
        .offset(y: animateNotification ? 0 : -200)
        .task {
            await loopAnimation()
        }
    }
    
    private func loopAnimation() async {
        try? await Task.sleep(for: .seconds(0.5))
        
        withAnimation(.smooth(duration: 0.7, extraBounce: 0.2)) {
            animateNotification = true
        }
        
        try? await Task.sleep(for: .seconds(4))
        
        withAnimation(.smooth(duration: 0.7, extraBounce: 0.2)) {
            animateNotification = false
        }
        
        try? await Task.sleep(for: .seconds(0.7))
        
        // Change the notification while it's offscreen
        if !config.notifications.isEmpty {
            currentNotificationIndex = (currentNotificationIndex + 1) % config.notifications.count
        }
        
        guard loopContinues else { return }
        try? await Task.sleep(for: .seconds(1.3))
        await loopAnimation()
    }
    
    private func askNotificationPermission() {
        Task { @MainActor in
            withAnimation(.smooth(duration: 0.3)) {
                askPermission = true
            }
            
            let status = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
            let authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            onPermissionChanged(status)
            
            askPermission = false
            self.authorization = authorization
            
            onPrimaryButtonTap()
        }
    }
}
