//
//  AudioIsland.swift
//  Punty
//
//  Created by Lorenzo Cerato on 24/08/25.
//

import Foundation
import SwiftUI
import UIKit
import StoreKit
import SegmentedPicker

struct AudioIsland: View {
    @Binding var isPlaying: Bool
    @Binding var currentTime: TimeInterval
    @Binding var duration: TimeInterval
    @Binding var playbackSpeed: Float
    
    // Add markers parameter
    let highlightEnabled: Bool
    let markers: [Marker]
    let availableSpeeds: [(label: String, value: Float)]
    let onPlayPause: () -> Void
    let onSkipBackward: () -> Void
    let onSkipForward: () -> Void
    let onSeek: (TimeInterval) -> Void
    let onSpeedChange: (Float) -> Void
    let onDelete: () -> Void
    let onExport: (_ format: String) -> Void
    let onHighlightChange: (Bool) -> Void
    
    let onScrollStart: () -> Void
    let onScrolling: (TimeInterval) -> Void
    let onScrollEnd: (TimeInterval) -> Void
    let onChangeCategory: () -> Void
    
    let hue: Double
    
    var frameHeight: CGFloat = 54
    
    @State private var isMenuExpanded: Bool = false
    @State private var menuPosition: CGRect = .zero
    @State private var menuHeight: CGFloat = 0
    
    var body: some View {
        ZStack {
            HStack(spacing: 12) {
                //Audio island
                ZStack(alignment: .trailing) {
                    // Audio Timeline with markers
                    AudioTimeline(
                        markers: markers,
                        duration: duration,
                        currentTime: currentTime,
                        onSeek: onSeek,
                        onScrollStart: onScrollStart,
                        onScrolling: onScrolling,
                        onScrollEnd: onScrollEnd,
                        hue: hue
                    )
                    
                    HStack {
                        //Controls
                        HStack(spacing: 10) {
                            Button {
                                onSkipBackward()
                            } label: {
                                Image(systemName: "15.arrow.trianglehead.counterclockwise")
                            }
                            .font(.system(size: 15))
                            .frame(width: 18)
                            
                            Button {
                                onPlayPause()
                            } label: {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            }
                            .font(.system(size: 18))
                            .frame(width: 18)
                            
                            Button {
                                onSkipForward()
                            } label: {
                                Image(systemName: "15.arrow.trianglehead.clockwise")
                            }
                            .font(.system(size: 15))
                            .frame(width: 18)
                        }
                        .foregroundStyle(.black)
                        .frame(height: frameHeight - 2)
                        .padding(.horizontal, 14)
                        .padding(.trailing, 14)
                        .background {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(LinearGradient(
                                    gradient: Gradient(stops: [
                                        .init(color: Color(hex: "#f7f7f7"), location: 0.8),
                                        .init(color: Color(hex: "#f7f7f7").opacity(0.0), location: 1.0)
                                    ]),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ))
                        }
                        Spacer()
                        //Time
                        Text(formatTime(currentTime))
                            .font(.system(size: 13, weight: .medium))
                            .frame(height: frameHeight - 2)
                            .padding(.horizontal, 14)
                            .padding(.leading, 6)
                            .contentTransition(.numericText())
                            .monospacedDigit()
                            .animation(.easeInOut, value: currentTime)
                            .background {
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(LinearGradient(
                                        gradient: Gradient(stops: [
                                            .init(color: Color(hex: "#f7f7f7"), location: 0.8),
                                            .init(color: Color(hex: "#f7f7f7").opacity(0.0), location: 1.0)
                                        ]),
                                        startPoint: .trailing,
                                        endPoint: .leading
                                    ))
                            }
                    }
                }
                .frame(height: frameHeight)
                .background {
                    RoundedRectangle(cornerRadius: 17)
                        .pillowMaterial()
                }
                
                //Ellipsis with integrated menu
                Button {
                    withAnimation(.smooth) {
                        isMenuExpanded = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(Angle(degrees: 90))
                        .foregroundStyle(.black)
                        .opacity(0.5)
                        .frame(width: frameHeight, height: frameHeight)
                        .background {
                            RoundedRectangle(cornerRadius: 17)
                                .pillowMaterial()
                        }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("AudioIslandSpace"))
                } action: { oldValue, newValue in
                    menuPosition = newValue
                }
            }
            .padding(.horizontal)
            .background {
                VStack {
                    Spacer()
                    LinearGradient(
                        gradient: Gradient(colors: [.clear, Color(.systemBackground)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 200)
                    .ignoresSafeArea(.all)
                }
                .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: "AudioIslandSpace")
        .overlay(alignment: .topLeading) {
            if isMenuExpanded {
                AudioMenu(
                    isMenuExpanded: $isMenuExpanded,
                    playbackSpeed: $playbackSpeed,
                    availableSpeeds: availableSpeeds,
                    hue: hue,
                    menuPosition: menuPosition,
                    onSpeedChange: onSpeedChange,
                    onDelete: onDelete,
                    onExport: onExport,
                    onHighlightChange: onHighlightChange,
                    onChangeCategory: onChangeCategory,
                    highlightEnabled: highlightEnabled
                )
                .ignoresSafeArea()
            }
        }
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.zeroFormattingBehavior = .pad
        
        if time >= 3600 {
            formatter.allowedUnits.insert(.hour)
        }
        
        return formatter.string(from: time) ?? "0:00"
    }
}

struct AudioTimeline: View {
    let markers: [Marker]
    let duration: TimeInterval
    let currentTime: TimeInterval
    let onSeek: (TimeInterval) -> Void
    
    let onScrollStart: () -> Void
    let onScrolling: (TimeInterval) -> Void
    let onScrollEnd: (TimeInterval) -> Void
    
    let hue: Double

    // Configuration
    private let pixelsPerSecond: CGFloat = 4.0
    private let timelineHeight: CGFloat = 54
    private let handleWidth: CGFloat = 2
    private let tickHeight: CGFloat = 6
    private let tickSpacing: TimeInterval = 5.0

    @State private var desiredOffsetX: CGFloat = 0
    @State private var isUserDragging: Bool = false
    @State private var lastUpdateTime: Date = Date()

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let halfWidth = width / 2
            let contentWidth = CGFloat(duration) * pixelsPerSecond
            let totalWidth = contentWidth + (2 * halfWidth) - 4

            HostingScrollView(
                desiredOffsetX: $desiredOffsetX,
                isUserDragging: $isUserDragging,
                showsIndicators: false,
                onScrollStarted: {
                    onScrollStart()
                },
                onScrolling: { offset in
                    let rawTime = TimeInterval(offset / pixelsPerSecond)
                    let clamped = min(max(0, rawTime), duration)
                    onScrolling(clamped)
                },
                onScrollEnded: { finalOffset in
                    let rawTime = TimeInterval(finalOffset / pixelsPerSecond)
                    let clamped = min(max(0, rawTime), duration)
                    onSeek(clamped)
                    onScrollEnd(clamped) // NEW
                }
            ) {
                ZStack(alignment: .leading) {
                    // Left padding (diagonal dashed)
                    DiagonalDashedPadding()
                        .frame(width: halfWidth, height: timelineHeight)
                        .position(x: halfWidth / 2, y: timelineHeight / 2)

                    // Timeline content (offset by halfWidth so content starts after left padding)
                    ZStack(alignment: .leading) {
                        TimelineBackground(
                            duration: duration,
                            pixelsPerSecond: pixelsPerSecond,
                            tickSpacing: tickSpacing,
                            tickHeight: tickHeight,
                            timelineHeight: timelineHeight
                        )
                        MarkerBlocks(
                            markers: markers,
                            duration: duration,
                            pixelsPerSecond: pixelsPerSecond,
                            timelineHeight: timelineHeight,
                            hue: hue,
                            currentTime: currentTime
                        )
                    }
                    .frame(width: contentWidth, height: timelineHeight)
                    .offset(x: halfWidth)

                    // Right padding
                    DiagonalDashedPadding()
                        .frame(width: halfWidth, height: timelineHeight)
                        .position(x: halfWidth + contentWidth + (halfWidth/2), y: timelineHeight/2)
                }
                .frame(width: totalWidth, height: timelineHeight)
            }
            .overlay(
                TimelineHandle(timelineHeight: timelineHeight, handleWidth: handleWidth)
                    .position(x: geometry.size.width / 2, y: timelineHeight / 2)
            )
            .onChange(of: currentTime) { oldTime, newTime in
                guard !isUserDragging else { return }
                
                let clampedTime = min(max(0, newTime), duration)
                let target = CGFloat(clampedTime) * pixelsPerSecond
                
                withAnimation(.linear(duration: 0.1)) {
                    desiredOffsetX = target
                }
            }
            .onAppear {
                // initial position
                let clampedTime = min(max(0, currentTime), duration)
                desiredOffsetX = CGFloat(clampedTime) * pixelsPerSecond
            }
        }
        .frame(height: timelineHeight)
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .background {
            RoundedRectangle(cornerRadius: 17).pillowMaterial()
        }
    }
}

struct AudioMenu: View {
    @Environment(\.requestReview) private var requestReview
    @Binding var isMenuExpanded: Bool
    @Binding var playbackSpeed: Float
    
    let availableSpeeds: [(label: String, value: Float)]
    let hue: Double
    let menuPosition: CGRect
    let onSpeedChange: (Float) -> Void
    let onDelete: () -> Void
    let onExport: (_ format: String) -> Void
    let onHighlightChange: (Bool) -> Void
    let onChangeCategory: () -> Void
    
    let highlightEnabled: Bool
    
    @State private var menuHeight: CGFloat = 0
    @State private var selectedAudioSpeed: Int? = 0
    @State private var selectedHighlightBool: Int? = 0
    @State private var isExportMode: Bool = false
    @State private var selectedExportFormat: Int? = 0
    private let exportFormats = ["Testo", "PDF"]
    
    // Initialize selectedAudioSpeed based on current playback speed
    private var initialSelectedAudioSpeed: Int? {
        if let currentIndex = availableSpeeds.firstIndex(where: { $0.value == playbackSpeed }) {
            return currentIndex
        }
        return 0
    }
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .foregroundStyle(.clear)
                .contentShape(.rect)
                .onTapGesture {
                    withAnimation(.smooth) {
                        isMenuExpanded = false
                    }
                }
                .allowsHitTesting(true)
            
            VStack {
                if isExportMode {
                    HStack {
                        ExportView()
                        Spacer()
                    }
                } else {
                    VStack(alignment: .leading) {
                        // Speed Control
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Velocità audio")
                                .font(.system(size: 13, weight: .medium))
                                .opacity(0.5)
                            
                            SegmentedPicker(
                                availableSpeeds.map { $0.label },
                                selectedIndex: Binding(
                                    get: { selectedAudioSpeed ?? initialSelectedAudioSpeed ?? 0 },
                                    set: { newIndex in
                                        selectedAudioSpeed = newIndex
                                        if let index = newIndex, index < availableSpeeds.count {
                                            onSpeedChange(availableSpeeds[index].value)
                                        }
                                    }
                                ),
                                selectionAlignment: .top,
                                content: { item, isSelected in
                                    Text(item)
                                        .foregroundColor(isSelected ? .black : .black.opacity(0.5))
                                        .font(.system(size: 14, weight: .medium))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 6)
                                },
                                selection: {
                                    Capsule().pillowMaterial()
                                })
                            .onAppear {
                                // Initialize the selected audio speed to match current playback speed
                                if let currentIndex = availableSpeeds.firstIndex(where: { $0.value == playbackSpeed }) {
                                    selectedAudioSpeed = currentIndex
                                } else {
                                    selectedAudioSpeed = 0
                                }
                            }
                            .padding(4)
                            .background {
                                Capsule()
                                    .fill(Color(.systemGray5))
                            }
                            .animation(.smooth, value: selectedAudioSpeed)
                        }
                        .padding(.bottom, 12)
                        
                        // Highlight or not (placeholder functionality)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Evidenzia testo")
                                .font(.system(size: 13, weight: .medium))
                                .opacity(0.5)
                            
                            SegmentedPicker(
                                ["Sì", "No"],
                                selectedIndex: Binding(
                                    get: { selectedHighlightBool },
                                    set: { newIndex in
                                        selectedHighlightBool = newIndex
                                        let boolValue = (newIndex ?? 0) == 0
                                        onHighlightChange(boolValue)
                                    }),
                                selectionAlignment: .top,
                                content: { item, isSelected in
                                    Text(item)
                                        .foregroundColor(isSelected ? .black : .black.opacity(0.5))
                                        .font(.system(size: 14, weight: .medium))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 6)
                                },
                                selection: {
                                    Capsule().pillowMaterial()
                                })
                            .onAppear {
                                selectedHighlightBool = highlightEnabled ? 0 : 1
                            }
                            .padding(4)
                            .background {
                                Capsule()
                                    .fill(Color(.systemGray5))
                            }
                            .animation(.smooth, value: selectedHighlightBool)
                        }
                        
                        Divider()
                            .padding(.vertical, 12)
                        
                        // Action buttons
                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                isMenuExpanded = false
                                onChangeCategory()
                            } label: {
                                HStack {
                                    Image(systemName: "pin.fill")
                                        .frame(width: 20)
                                    Text("Cambia categoria")
                                    Spacer(minLength: 0)
                                }
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.black)
                                .opacity(0.5)
                            }
                            
                            Button {
                                withAnimation(.smooth) {
                                    isExportMode = true
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "square.and.arrow.up")
                                        .frame(width: 20)
                                    Text("Esporta appunti")
                                    Spacer(minLength: 0)
                                }
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.black)
                                .opacity(0.5)
                            }
                            
                            Button {
                                isMenuExpanded = false
                                onExport("Audio")
                            } label: {
                                HStack {
                                    Image(systemName: "airpods.max")
                                        .frame(width: 20)
                                    Text("Esporta audio")
                                    Spacer(minLength: 0)
                                }
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.black)
                                .opacity(0.5)
                            }
                        }
                        
                        Divider()
                            .padding(.vertical, 6)
                        
                        Button {
                            isMenuExpanded = false
                            onDelete()
                        } label: {
                            HStack {
                                Image(systemName: "trash")
                                    .frame(width: 20)
                                Text("Elimina")
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.red)
                            .opacity(0.8)
                        }
                    }
                }
            }
            .padding()
            .frame(width: 220)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear {
                            menuHeight = proxy.size.height
                        }
                        .onChange(of: proxy.size.height) { _, newHeight in
                            menuHeight = newHeight
                        }
                }
            )
            .background {
                RoundedRectangle(cornerRadius: 17).pillowMaterial()
            }
            .transition(.blurReplace.combined(with: .scale(0.8)))
            .offset(
                x: menuPosition.minX - 220 + menuPosition.width,
                y: -menuHeight - 12
            )
        }
        .ignoresSafeArea()
    }
    
    private func ExportView() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                isExportMode = false
            } label: {
                HStack(alignment: .center, spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15))
                    
                    Text("Scegli formato")
                        .font(.system(size: 13))
                }
                .opacity(0.5)
                .fontWeight(.medium)
                .foregroundStyle(.black)
            }
            
            SegmentedPicker(
                exportFormats,
                selectedIndex: $selectedExportFormat,
                selectionAlignment: .top,
                content: { item, isSelected in
                    Text(item)
                        .foregroundColor(isSelected ? .black : .black.opacity(0.5))
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                },
                selection: {
                    Capsule().pillowMaterial()
                }
            )
            .padding(4)
            .background {
                Capsule()
                    .fill(Color(.systemGray5))
            }
            .animation(.smooth, value: selectedExportFormat)
            
            Button {
                // Close menu
                isMenuExpanded = false
                isExportMode = false
                // Call placeholder export
                let format = exportFormats[selectedExportFormat ?? 0]
                print("Exporting note as \(exportFormats[selectedExportFormat ?? 0])")
                onExport(format)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                    Text("Esporta")
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .frame(height: 40)
                .padding(.horizontal, 18)
                .background {
                    Capsule()
                        .fill(.black)
                        .shadow(color: .black.opacity(0.1), radius: 12, y: 6)
                }
            }
            .padding(.top, 6)
        }
    }
}

struct TimelineHandle: View {
    let timelineHeight: CGFloat
    let handleWidth: CGFloat
    
    var body: some View {
        Image("Handle")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: timelineHeight * 0.9)
    }
}

struct TimelineBackground: View {
    let duration: TimeInterval
    let pixelsPerSecond: CGFloat
    let tickSpacing: TimeInterval
    let tickHeight: CGFloat
    let timelineHeight: CGFloat
    
    // Define a manageable duration for each canvas chunk (e.g., 600s = 10 minutes)
    private let chunkDuration: TimeInterval = 600.0

    var body: some View {
        let contentWidth = CGFloat(duration) * pixelsPerSecond
        
        // Calculate chunk properties
        let numChunks = Int(ceil(duration / chunkDuration))
        let chunkWidth = CGFloat(chunkDuration) * pixelsPerSecond

        ZStack(alignment: .leading) {
            // 1. The background gradient (this is cheap and can be one large view)
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: Color(hex: "#f7f7f7").opacity(0.1), location: 0.0),
                    .init(color: Color(hex: "#f7f7f7").opacity(0.05), location: 0.5),
                    .init(color: Color(hex: "#f7f7f7").opacity(0.1), location: 1.0)
                ]),
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: contentWidth, height: timelineHeight)

            // 2. The Ticks (drawn in a horizontal stack of smaller chunks)
            HStack(spacing: 0) {
                ForEach(0..<numChunks, id: \.self) { index in
                    // Calculate the time range for this specific chunk
                    let chunkStartTime = TimeInterval(index) * chunkDuration
                    let currentChunkDuration = min(chunkDuration, duration - chunkStartTime)
                    let currentChunkWidth = CGFloat(currentChunkDuration) * pixelsPerSecond

                    if currentChunkWidth > 0 {
                        Canvas { context, size in
                            // Find the first tick time within or after this chunk starts
                            let firstTickTime = ceil(chunkStartTime / tickSpacing) * tickSpacing
                            
                            var t = firstTickTime
                            while t < (chunkStartTime + currentChunkDuration) + 1e-6 {
                                // Calculate x position *relative to this chunk's start time*
                                let x = CGFloat(t - chunkStartTime) * pixelsPerSecond
                                
                                // Draw the tick
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: 4))
                                p.addLine(to: CGPoint(x: x, y: tickHeight + 4))
                                context.stroke(p, with: .color(.gray.opacity(0.3)), lineWidth: 0.5)
                                
                                t += tickSpacing
                            }
                        }
                        .frame(width: currentChunkWidth, height: timelineHeight)
                    }
                }
            }
            .frame(width: contentWidth, height: timelineHeight, alignment: .leading)
            .allowsHitTesting(false)
        }
    }
}

struct MarkerBlocks: View {
    let markers: [Marker]
    let duration: TimeInterval
    let pixelsPerSecond: CGFloat
    let timelineHeight: CGFloat
    let hue: Double
    let currentTime: TimeInterval
    
    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(sortedMarkers, id: \.self) { marker in
                MarkerBlock(
                    marker: marker,
                    duration: duration,
                    pixelsPerSecond: pixelsPerSecond,
                    timelineHeight: timelineHeight,
                    hue: hue,
                    currentTime: currentTime
                )
            }
        }
    }
    
    private var sortedMarkers: [Marker] {
        markers.sorted { $0.start < $1.start }
    }
}

struct MarkerBlock: View {
    let marker: Marker
    let duration: TimeInterval
    let pixelsPerSecond: CGFloat
    let timelineHeight: CGFloat
    let hue: Double
    let currentTime: TimeInterval
    
    private var blockWidth: CGFloat {
        let effectiveEnd = min(Double(marker.end), duration)
        let blockDuration = max(0, effectiveEnd - Double(marker.start))
        return CGFloat(blockDuration) * pixelsPerSecond
    }
    
    private var blockOffset: CGFloat {
        CGFloat(marker.start) * pixelsPerSecond
    }
    
    private var isHovered: Bool {
        return currentTime >= marker.start && currentTime <= (marker.end - 1) && currentTime != 0
    }
    
    var body: some View {
        HStack(spacing: 0) {
            // Marker content
            HStack(spacing: 6) {
                Text(marker.title ?? "Senza nome")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: blockWidth - 4, height: timelineHeight * 0.6)
            .foregroundStyle(isHovered ? Color(hue: hue / 360, saturation: Theme.Saturation.primary, brightness: Theme.Brightness.primary) : .gray)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(isHovered ?
                          Color(hue: hue / 360, saturation: Theme.Saturation.gradientTop, brightness: Theme.Brightness.gradientTop)
                          : Color(UIColor.systemGray5)
                    )
            }
            .animation(.easeInOut, value: isHovered)
        }
        .offset(x: blockOffset)
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        if minutes > 0 {
            return "\(minutes)m\(seconds)s"
        } else {
            return "\(seconds)s"
        }
    }
}

struct HostingScrollView<Content: View>: UIViewRepresentable {
    @Binding var desiredOffsetX: CGFloat
    @Binding var isUserDragging: Bool
    let showsIndicators: Bool
    let onScrollStarted: (() -> Void)?
    let onScrolling: ((CGFloat) -> Void)?
    let onScrollEnded: ((CGFloat) -> Void)?
    let content: Content

    init(desiredOffsetX: Binding<CGFloat>,
         isUserDragging: Binding<Bool>,
         showsIndicators: Bool = false,
         onScrollStarted: (() -> Void)? = nil,
         onScrolling: ((CGFloat) -> Void)? = nil,
         onScrollEnded: ((CGFloat) -> Void)? = nil,
         @ViewBuilder content: () -> Content) {
        self._desiredOffsetX = desiredOffsetX
        self._isUserDragging = isUserDragging
        self.showsIndicators = showsIndicators
        self.onScrollStarted = onScrollStarted
        self.onScrolling = onScrolling
        self.onScrollEnded = onScrollEnded
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            hostingController: UIHostingController(rootView: content),
            desiredOffset: $desiredOffsetX,
            isUserDragging: $isUserDragging,
            onStarted: onScrollStarted,
            onScrolling: onScrolling,
            onEnded: onScrollEnded
        )
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.showsHorizontalScrollIndicator = showsIndicators
        scrollView.alwaysBounceHorizontal = true
        scrollView.alwaysBounceVertical = false
        scrollView.bounces = true
        scrollView.delegate = context.coordinator
        scrollView.backgroundColor = .clear
        scrollView.contentInsetAdjustmentBehavior = .never

        let host = context.coordinator.hostingController
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(host.view)

        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            host.view.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])

        return scrollView
    }

    func updateUIView(_ uiView: UIScrollView, context: Context) {
        context.coordinator.hostingController.rootView = content
        uiView.setNeedsLayout()
        uiView.layoutIfNeeded()

        let maxOffsetX = max(0, uiView.contentSize.width - uiView.bounds.width)
        let clamped = min(max(0, desiredOffsetX), maxOffsetX)

        if !context.coordinator.programmaticUpdating && !context.coordinator.isDragging {
            let currentX = uiView.contentOffset.x
            let difference = abs(currentX - clamped)
            
            // Only update if there's a meaningful difference
            if difference > 0.5 {
                context.coordinator.programmaticUpdating = true
                
                // Set content offset directly without animation for smoother linear movement
                UIView.animate(withDuration: 0.1, delay: 0, options: [.curveLinear, .allowUserInteraction]) {
                    uiView.contentOffset = CGPoint(x: clamped, y: 0)
                }
                
                // Reset the flag immediately since we're not using animation
                context.coordinator.programmaticUpdating = false
            }
        }
    }

    // Coordinator as UIScrollViewDelegate
    class Coordinator: NSObject, UIScrollViewDelegate {
        var hostingController: UIHostingController<Content>
        @Binding var desiredOffset: CGFloat
        @Binding var isUserDragging: Bool
        var programmaticUpdating: Bool = false
        var isDragging: Bool = false
        let onStarted: (() -> Void)?
        let onScrolling: ((CGFloat) -> Void)?
        let onEnded: ((CGFloat) -> Void)?

        init(hostingController: UIHostingController<Content>,
             desiredOffset: Binding<CGFloat>,
             isUserDragging: Binding<Bool>,
             onStarted: (() -> Void)?,
             onScrolling: ((CGFloat) -> Void)?,
             onEnded: ((CGFloat) -> Void)?) {
            self.hostingController = hostingController
            self._desiredOffset = desiredOffset
            self._isUserDragging = isUserDragging
            self.onStarted = onStarted
            self.onScrolling = onScrolling
            self.onEnded = onEnded
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            isDragging = true
            isUserDragging = true
            programmaticUpdating = false
            onStarted?()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if !programmaticUpdating {
                desiredOffset = scrollView.contentOffset.x
                onScrolling?(scrollView.contentOffset.x)
            }
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate {
                isDragging = false
                isUserDragging = false
                onEnded?(scrollView.contentOffset.x)
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            isDragging = false
            isUserDragging = false
            onEnded?(scrollView.contentOffset.x)
        }
    }
}

struct DiagonalDashedPadding: View {
    var body: some View {
        Canvas { context, size in
            let lineSpacing: CGFloat = 6
            let dashLength: CGFloat = 2
            let gapLength: CGFloat = 2
            let height = size.height - 2
            
            context.stroke(
                Path { path in
                    // Create diagonal dashed lines pattern
                    let numberOfLines = Int((size.width + height) / lineSpacing) + 2
                    
                    for i in 0..<numberOfLines {
                        let offset = CGFloat(i) * lineSpacing - height
                        
                        // Create a dashed line from bottom-left to top-right
                        var currentX = offset
                        var currentY = height
                        
                        while currentX < size.width && currentY > 0 {
                            let endX = min(currentX + dashLength, size.width)
                            let endY = max(currentY - dashLength, 0)
                            
                            if currentX >= 0 && currentX <= size.width {
                                path.move(to: CGPoint(x: currentX, y: currentY))
                                path.addLine(to: CGPoint(x: endX, y: endY))
                            }
                            
                            currentX += dashLength + gapLength
                            currentY -= dashLength + gapLength
                        }
                    }
                },
                with: .color(.gray.opacity(0.3)),
                lineWidth: 0.5
            )
        }
    }
}
