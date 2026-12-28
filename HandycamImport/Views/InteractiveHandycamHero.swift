import SwiftUI
import UIKit

/// Interactive 3D Sony Handycam DCR-SX30 hero graphic with drag-to-spin physics,
/// tap bounce + haptic feedback, and a hidden retro camcorder REC easter egg after 3 taps.
struct InteractiveHandycamHero: View {
    @State private var yaw: Double = 0
    @State private var pitch: Double = 0
    @State private var spinOffset: Double = 0
    @State private var scale: CGFloat = 1.0
    @State private var tapCount: Int = 0
    @State private var easterEggActive: Bool = false
    @State private var blinkOn: Bool = true
    @State private var recSeconds: Int = 0
    @State private var flashOpacity: Double = 0

    private let timer = Timer.publish(every: 0.65, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Image("HandycamHero")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 168)
                    .scaleEffect(scale)
                    .rotation3DEffect(
                        .degrees(yaw + spinOffset),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 0.55
                    )
                    .rotation3DEffect(
                        .degrees(pitch),
                        axis: (x: 1, y: 0, z: 0),
                        perspective: 0.55
                    )
                    .overlay {
                        // Subtle camera shutter/lens flash on tap
                        Circle()
                            .fill(.white.opacity(flashOpacity))
                            .frame(width: 90, height: 90)
                            .blur(radius: 18)
                            .offset(x: -44, y: 4)
                            .allowsHitTesting(false)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { value in
                                yaw = Double(value.translation.width) * 0.65
                                pitch = max(min(Double(-value.translation.height) * 0.35, 32), -32)
                            }
                            .onEnded { value in
                                let velocityX = value.predictedEndTranslation.width - value.translation.width
                                if abs(velocityX) > 140 {
                                    // Flick to do a full 360° spin!
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    let dir: Double = velocityX > 0 ? 360 : -360
                                    withAnimation(.spring(response: 0.85, dampingFraction: 0.68)) {
                                        spinOffset += dir
                                        yaw = 0
                                        pitch = 0
                                    }
                                } else {
                                    withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) {
                                        yaw = 0
                                        pitch = 0
                                    }
                                }
                            }
                    )
                    .onTapGesture {
                        handleTap()
                    }
            }

            if easterEggActive {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                        .opacity(blinkOn ? 1 : 0.2)
                    Text("REC")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.red)
                    Text("SP · 60x · \(formattedTimecode)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .handycamGlassCapsule()
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.top, 10)
        .onReceive(timer) { _ in
            guard easterEggActive else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                blinkOn.toggle()
            }
            if blinkOn {
                recSeconds += 1
            }
        }
    }

    private var formattedTimecode: String {
        let mins = (recSeconds % 3600) / 60
        let secs = recSeconds % 60
        return String(format: "00:%02d:%02d", mins, secs)
    }

    private func handleTap() {
        tapCount += 1
        UIImpactFeedbackGenerator(style: tapCount >= 3 ? .rigid : .light).impactOccurred()

        // Tactile squish & lens flash
        withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) {
            scale = 1.08
            flashOpacity = 0.55
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                scale = 1.0
                flashOpacity = 0
            }
        }

        if tapCount == 3 {
            // Unlock retro REC easter egg + celebratory 360° spin!
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.85, dampingFraction: 0.65)) {
                spinOffset += 360
                easterEggActive = true
            }
        } else if tapCount > 3 && easterEggActive {
            // Subsequent taps give a playful spin or toggle REC off on 6th tap
            if tapCount % 3 == 0 {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    easterEggActive = false
                    recSeconds = 0
                }
            } else {
                withAnimation(.spring(response: 0.75, dampingFraction: 0.62)) {
                    spinOffset += 360
                }
            }
        } else {
            // Playful little wiggle on tap 1 & 2
            withAnimation(.spring(response: 0.35, dampingFraction: 0.42)) {
                yaw = tapCount % 2 == 1 ? 16 : -16
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                    yaw = 0
                }
            }
        }
    }
}
