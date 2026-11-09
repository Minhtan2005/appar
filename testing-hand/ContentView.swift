//
//  ContentView.swift
//  AR Hand Interaction
//

import SwiftUI

struct ContentView: View {
    @StateObject private var manager = ARInteractionManager()
    @State private var showInstructionSheet = false

    var body: some View {
        ZStack {
            // 1. Lớp AR Camera View toàn màn hình
            ARViewContainer(manager: manager)
                .ignoresSafeArea()

            // 2. Lớp hiển thị Hand Landmarks (khung xương ngón tay & điểm pinch)
            if manager.showHandLandmarks {
                HandLandmarkOverlayView(
                    hands: manager.detectedHands,
                    isDebugMode: manager.isDebugMode
                )
                .ignoresSafeArea()
            }

            // 3. Giao diện HUD Overlay
            VStack {
                // Top Status Bar
                topStatusBar
                    .padding(.horizontal)
                    .padding(.top, 48)

                // Performance & Calibration Stats Pill (Hiện khi bật Debug)
                if manager.isDebugMode {
                    VStack(spacing: 3) {
                        HStack(spacing: 6) {
                            Text("Độ trễ AI: \(manager.inferenceLatencyMs)ms")
                            Text("•")
                            Text("Tay: \(manager.detectedHands.count)")
                            Text("•")
                            Text(manager.isMirrorMode ? "Mirror: BẬT" : "Mirror: TẮT")
                            if manager.isOcclusionSupported {
                                Text("•")
                                Text(manager.isOcclusionEnabled ? "Occlusion: Bật" : "Occlusion: Tắt")
                            }
                        }
                        if !manager.debugMetricsText.isEmpty {
                            Text(manager.debugMetricsText)
                        }
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(red: 0.0, green: 1.0, blue: 0.8))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.65))
                    .clipShape(Capsule())
                    .padding(.top, 4)
                }

                // Notification Toast
                if let notification = manager.notificationMessage {
                    toastBanner(text: notification)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .padding(.top, 8)
                }

                Spacer()

                // Gesture Status Card
                gestureStatusCard
                    .padding(.horizontal)
                    .padding(.bottom, 12)

                // Bottom Control Dock
                bottomControlDock
                    .padding(.horizontal)
                    .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showInstructionSheet) {
            InstructionSheetView()
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: manager.currentGesture)
        .animation(.easeInOut(duration: 0.25), value: manager.notificationMessage)
        .animation(.easeInOut(duration: 0.25), value: manager.isDebugMode)
    }

    // MARK: - Top Status Bar
    private var topStatusBar: some View {
        HStack(spacing: 8) {
            // Tracking Status Pill
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(manager.trackingStatus.color))
                    .frame(width: 8, height: 8)
                Text(manager.trackingStatus.description)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.6))
            .clipShape(Capsule())

            Spacer()

            // Mirror Mode Button (Lật ảnh)
            Button(action: {
                manager.toggleMirrorMode()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: manager.isMirrorMode ? "arrow.left.and.right.righttriangle.left.righttriangle.right.fill" : "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    Text("Lật ảnh")
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(manager.isMirrorMode ? .yellow : .white)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(manager.isMirrorMode ? Color.yellow.opacity(0.3) : Color.black.opacity(0.6))
                .clipShape(Capsule())
            }

            // Interaction Mode Pill
            Button(action: {
                manager.toggleInteractionMode()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: manager.interactionMode.icon)
                    Text(manager.interactionMode.rawValue)
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(manager.interactionMode == .move ? Color.blue.opacity(0.85) : Color.purple.opacity(0.85))
                .clipShape(Capsule())
            }

            // Debug Toggle Button
            Button(action: {
                manager.isDebugMode.toggle()
            }) {
                Image(systemName: manager.isDebugMode ? "ladybug.fill" : "ladybug")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(manager.isDebugMode ? .yellow : .white)
                    .frame(width: 32, height: 32)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Circle())
            }

            // Info / Help Button
            Button(action: {
                showInstructionSheet = true
            }) {
                Image(systemName: "questionmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.black.opacity(0.6))
                    .clipShape(Circle())
            }
        }
    }

    // MARK: - Toast Banner
    private func toastBanner(text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.85))
            .clipShape(Capsule())
            .shadow(radius: 4)
    }

    // MARK: - Gesture Status Card
    private var gestureStatusCard: some View {
        HStack(spacing: 12) {
            Image(systemName: manager.currentGesture.icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(gestureColor(manager.currentGesture))
                .frame(width: 44, height: 44)
                .background(gestureColor(manager.currentGesture).opacity(0.2))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(manager.currentGesture.rawValue)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)

                    if manager.isScalingActive {
                        Text("• Phóng to/thu nhỏ (\(manager.currentScalePercent)%)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.orange)
                    } else if manager.isCharacterSelected {
                        Text("• Đang cầm nhấc robot")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.green)
                    }
                }

                Text(manager.currentGesture.instructionText)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.85))
            }

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.7))
        .background(.ultraThinMaterial)
        .cornerRadius(16)
    }

    private func gestureColor(_ gesture: HandGesture) -> Color {
        switch gesture {
        case .none: return .gray
        case .openPalm: return .blue
        case .pinch: return .green
        case .victory: return .orange
        case .fist: return .red
        }
    }

    // MARK: - Bottom Control Dock
    private var bottomControlDock: some View {
        VStack(spacing: 10) {
            // Debug Row (Nếu bật Debug Mode)
            if manager.isDebugMode {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Toggle("Khung xương tay", isOn: $manager.showHandLandmarks)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .toggleStyle(SwitchToggleStyle(tint: .green))

                        if manager.isOcclusionSupported {
                            Button(action: {
                                manager.toggleOcclusionSetting()
                            }) {
                                Text(manager.isOcclusionEnabled ? "Tắt Occlusion" : "Bật Occlusion")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(manager.isOcclusionEnabled ? Color.green.opacity(0.7) : Color.gray.opacity(0.7))
                                    .cornerRadius(6)
                            }
                        }

                        Spacer()

                        Button(action: {
                            manager.performLegacyAttachMesh()
                        }) {
                            Label("Khối đỏ", systemImage: "cube.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.red.opacity(0.8))
                                .cornerRadius(6)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.55))
                .cornerRadius(10)
            }

            // Main Actions Row
            HStack(spacing: 12) {
                // Reset / Summon Button
                Button(action: {
                    manager.resetCharacterPosition()
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 18))
                        Text(manager.isTemporaryPlacement ? "Đặt xuống bàn" : (manager.isCharacterPlaced ? "Đặt lại vị trí" : "Triệu hồi"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.blue.opacity(0.85))
                    .cornerRadius(14)
                }

                // Animation Test Menu
                Menu {
                    ForEach(CharacterAnimationState.allCases, id: \.self) { anim in
                        Button(action: {
                            manager.triggerAnimationTest(anim)
                        }) {
                            Label(anim.rawValue, systemImage: anim.icon)
                        }
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "figure.walk.motion")
                            .font(.system(size: 18))
                        Text("Hoạt ảnh")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.2))
                    .cornerRadius(14)
                }

                // Toggle Mode Button
                Button(action: {
                    manager.toggleInteractionMode()
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: manager.interactionMode.icon)
                            .font(.system(size: 18))
                        Text(manager.interactionMode.rawValue)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(manager.interactionMode == .move ? Color.green.opacity(0.85) : Color.purple.opacity(0.85))
                    .cornerRadius(14)
                }
            }
        }
        .padding(10)
        .background(Color.black.opacity(0.55))
        .background(.ultraThinMaterial)
        .cornerRadius(20)
    }
}
