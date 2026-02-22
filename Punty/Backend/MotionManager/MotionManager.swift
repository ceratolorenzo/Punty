//
//  MotionManager.swift
//  Punty
//
//  Created by Lorenzo Cerato on 14/08/25.
//

import Foundation
import SwiftUI
import CoreMotion

class MotionManager: ObservableObject {
    private var motionManager = CMMotionManager()
    private var displayLink: CADisplayLink?
    
    // Raw device motion
    @Published var deviceRoll: Double = 0.0
    
    // Physics simulation parameters
    @Published var frequency: Double = 2.0      // Natural frequency (Hz)
    @Published var dampingRatio: Double = 0.4   // Damping ratio (0-1)
    @Published var amplitude: Double = 1      // Maximum amplitude (degrees)
    @Published var sensitivity: Double = 0.05    // Device motion sensitivity
    
    // Physics state variables
    private var targetAngle: Double = 0.0
    private var currentAngle: Double = 0.0
    private var velocity: Double = 0.0
    private var lastTime: CFTimeInterval = 0.0
    
    // Output
    @Published var roll: Double = 0.0
    
    init() {
        setupMotionManager()
        setupDisplayLink()
    }
    
    private func setupMotionManager() {
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let motion = motion else { return }

            let attitude = motion.attitude
            var degrees: Double = 0.0

            // Use interface orientation so it matches the UI, not just the hardware orientation
            let orientation = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first?.interfaceOrientation ?? .portrait

            switch orientation {
            case .landscapeLeft:
                // In landscapeLeft, horizontal tilt feels like -pitch
                degrees = attitude.pitch * 180 / .pi
            case .landscapeRight:
                // In landscapeRight, horizontal tilt feels like pitch
                degrees = -attitude.pitch * 180 / .pi
            case .portraitUpsideDown:
                // Optional: flip if you want correct upside-down handling
                degrees = attitude.roll * 180 / .pi
            default: // .portrait
                degrees = -attitude.roll * 180 / .pi
            }

            self.deviceRoll = degrees
            self.updateTargetAngle(degrees)
        }
    }
    
    private func setupDisplayLink() {
        displayLink = CADisplayLink(target: self, selector: #selector(updatePhysics))
        displayLink?.preferredFramesPerSecond = 30
        displayLink?.add(to: .main, forMode: .common)
        lastTime = CACurrentMediaTime()
    }
    
    private func updateTargetAngle(_ deviceAngle: Double) {
        // Apply sensitivity and clamp the target
        let scaledAngle = deviceAngle * sensitivity
        targetAngle = max(min(scaledAngle, amplitude), -amplitude)
    }
    
    @objc private func updatePhysics() {
        let currentTime = CACurrentMediaTime()
        let deltaTime = currentTime - lastTime
        lastTime = currentTime
        
        // Skip if delta time is too large (app was backgrounded)
        guard deltaTime < 0.1 else { return }
        
        // Physics simulation using damped harmonic oscillator
        let omega = 2.0 * Double.pi * frequency  // Angular frequency
        let dampingCoeff = 2.0 * dampingRatio * omega
        
        // Calculate forces
        let springForce = -omega * omega * (currentAngle - targetAngle)
        let dampingForce = -dampingCoeff * velocity
        let acceleration = springForce + dampingForce
        
        // Update velocity and position using Verlet integration
        velocity += acceleration * deltaTime
        currentAngle += velocity * deltaTime
        
        // Update the published value
        DispatchQueue.main.async {
            self.roll = self.currentAngle
        }
    }
    
    deinit {
        displayLink?.invalidate()
        motionManager.stopDeviceMotionUpdates()
    }
}
