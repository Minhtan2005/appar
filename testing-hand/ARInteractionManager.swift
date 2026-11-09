//
//  ARInteractionManager.swift
//  AR Hand Interaction
//

import UIKit
import SceneKit
import ARKit
import SwiftUI

final class ARInteractionManager: NSObject, ObservableObject, ARSessionDelegate, ARSCNViewDelegate {
    // MARK: - Published Properties for UI
    @Published var trackingStatus: ARTrackingStatus = .initializing
    @Published var currentGesture: HandGesture = .none
    @Published var interactionMode: InteractionMode = .move
    @Published var isCharacterPlaced: Bool = false
    @Published var isCharacterSelected: Bool = false
    @Published var isDebugMode: Bool = false
    @Published var showHandLandmarks: Bool = true
    @Published var isOcclusionEnabled: Bool = true
    @Published var isOcclusionSupported: Bool = false
    @Published var handLandmarks: HandLandmarks = HandLandmarks()
    @Published var detectedHands: [HandData] = []
    @Published var detectedPlanesCount: Int = 0
    @Published var notificationMessage: String?
    @Published var inferenceLatencyMs: Int = 0
    @Published var isScalingActive: Bool = false
    @Published var currentScalePercent: Int = 100

    // MARK: - SceneKit & ARKit References
    weak var arView: ARSCNView?
    private var characterNode: CharacterNode?
    private var characterAnchor: ARAnchor?
    private var lightingNode: SCNNode?

    // Hand Tracking Manager
    private let handTracker = HandTrackingManager()
    private var cachedViewportSize: CGSize = UIScreen.main.bounds.size

    // Interaction State Machine
    private var lastPinchPoint: CGPoint?
    private var isDraggingCharacter: Bool = false
    private var isHovered: Bool = false
    private var lastPrimaryGesture: HandGesture = .none
    private var modeSwitchCooldown: TimeInterval = 0
    private var lastSpawnTime: TimeInterval = 0
    private let spawnCooldown: TimeInterval = 1.8 // Chống kích hoạt lặp triệu hồi khi giữ bàn tay xòe

    // Two-Hand Scaling
    private var initialTwoHandDistance: CGFloat?
    private var initialCharacterScale: Float = 1.0

    // Hand Rotation Smoothing
    private var targetAngleY: Float = 0
    private let maxAngularVelocity: Float = 0.08

    // Legacy Support (Tạo khối Debug)
    private let legacyOperationManager = OperationManager()

    // MARK: - Initialization
    override init() {
        super.init()
        setupHandTrackerCallbacks()
    }

    // MARK: - Setup AR Scene
    func configureARView(_ view: ARSCNView) {
        self.arView = view
        self.cachedViewportSize = view.bounds.size.width > 0 ? view.bounds.size : UIScreen.main.bounds.size
        view.session.delegate = self
        view.delegate = self

        // SceneKit configuration
        view.autoenablesDefaultLighting = false
        view.automaticallyUpdatesLighting = true
        view.scene = SCNScene()

        setupEnvironmentLighting(in: view)
        startARSession()
    }

    func updateViewportSize(_ size: CGSize) {
        if size.width > 0 && size.height > 0 {
            self.cachedViewportSize = size
        }
    }

    func startARSession() {
        guard let arView = arView, ARWorldTrackingConfiguration.isSupported else {
            DispatchQueue.main.async { self.trackingStatus = .notAvailable }
            return
        }

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal] // Nhận diện mặt bàn và sàn nhà
        configuration.environmentTexturing = .automatic
        configuration.isLightEstimationEnabled = true

        // Kiểm tra phần cứng có hỗ trợ People/Hand Occlusion không
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            self.isOcclusionSupported = true
            if isOcclusionEnabled {
                configuration.frameSemantics.insert(.personSegmentationWithDepth)
            }
        }

        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        DispatchQueue.main.async {
            self.trackingStatus = .initializing
            self.detectedPlanesCount = 0
        }
    }

    func toggleOcclusionSetting() {
        isOcclusionEnabled.toggle()
        guard let arView = arView, ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) else { return }

        if let config = arView.session.configuration as? ARWorldTrackingConfiguration {
            if isOcclusionEnabled {
                config.frameSemantics.insert(.personSegmentationWithDepth)
                showNotification("Đã bật Hand / Person Occlusion")
            } else {
                config.frameSemantics.remove(.personSegmentationWithDepth)
                showNotification("Đã tắt Hand / Person Occlusion")
            }
            arView.session.run(config)
        }
    }

    // MARK: - Lighting & Shadows
    private func setupEnvironmentLighting(in view: ARSCNView) {
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.intensity = 800
        ambientLight.color = UIColor.white
        let ambientNode = SCNNode()
        ambientNode.light = ambientLight
        view.scene.rootNode.addChildNode(ambientNode)

        let dirLight = SCNLight()
        dirLight.type = .directional
        dirLight.intensity = 1200
        dirLight.castsShadow = true
        dirLight.shadowMode = .deferred
        dirLight.shadowColor = UIColor.black.withAlphaComponent(0.45)
        dirLight.shadowRadius = 8.0
        dirLight.shadowSampleCount = 8

        let dirLightNode = SCNNode()
        dirLightNode.light = dirLight
        dirLightNode.position = SCNVector3(1.0, 3.0, 1.5)
        dirLightNode.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
        view.scene.rootNode.addChildNode(dirLightNode)
        self.lightingNode = dirLightNode
    }

    // MARK: - Hand Tracking Callbacks
    private func setupHandTrackerCallbacks() {
        handTracker.onHandsDetected = { [weak self] hands, twoHandDistance, latency in
            guard let self = self else { return }
            self.detectedHands = hands
            self.inferenceLatencyMs = latency

            if let primary = hands.first {
                self.currentGesture = primary.gesture
                self.handLandmarks = primary.landmarks
            }

            self.processAdvancedHandInteraction(hands: hands, twoHandDistance: twoHandDistance)
        }

        handTracker.onNoHandDetected = { [weak self] in
            guard let self = self else { return }
            self.currentGesture = .none
            self.handLandmarks = HandLandmarks()
            self.detectedHands = []
            self.endInteraction()
        }
    }

    // MARK: - ARSessionDelegate
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let displayTransform = frame.displayTransform(for: .portrait, viewportSize: cachedViewportSize)
        handTracker.processFrame(
            pixelBuffer: frame.capturedImage,
            viewportSize: cachedViewportSize,
            displayTransform: displayTransform
        )
    }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            switch camera.trackingState {
            case .notAvailable:
                self.trackingStatus = .notAvailable
            case .limited(let reason):
                switch reason {
                case .initializing:
                    self.trackingStatus = .initializing
                case .excessiveMotion:
                    self.trackingStatus = .excessiveMotion
                case .insufficientFeatures:
                    self.trackingStatus = .insufficientFeatures
                case .relocalizing:
                    self.trackingStatus = .relocalizing
                @unknown default:
                    self.trackingStatus = .notAvailable
                }
            case .normal:
                self.trackingStatus = .normal
            }
        }
    }

    func sessionWasInterrupted(_ session: ARSession) {
        DispatchQueue.main.async {
            self.trackingStatus = .notAvailable
            self.showNotification("AR bị gián đoạn")
        }
    }

    func sessionInterruptionEnded(_ session: ARSession) {
        startARSession()
    }

    // MARK: - ARSCNViewDelegate (Planes)
    func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
        if anchor is ARPlaneAnchor {
            DispatchQueue.main.async {
                self.detectedPlanesCount += 1
                if !self.isCharacterPlaced {
                    self.showNotification("Đã tìm thấy mặt bàn! Hãy xòe tay để triệu hồi robot.")
                }
            }
        }
    }

    func renderer(_ renderer: SCNSceneRenderer, didRemove node: SCNNode, for anchor: ARAnchor) {
        if anchor is ARPlaneAnchor {
            DispatchQueue.main.async {
                self.detectedPlanesCount = max(0, self.detectedPlanesCount - 1)
            }
        }
    }

    // MARK: - Advanced Multi-Hand Interaction Engine
    private func processAdvancedHandInteraction(hands: [HandData], twoHandDistance: CGFloat?) {
        let now = CACurrentMediaTime()

        // 1. Two-Hand Scaling (Phóng to / Thu nhỏ bằng 2 tay)
        if hands.count >= 2, let dist = twoHandDistance, let character = characterNode {
            handleTwoHandScaling(dist: dist, character: character)
            if isScalingActive { return }
        } else {
            isScalingActive = false
            initialTwoHandDistance = nil
        }

        guard let primaryHand = hands.first else {
            endInteraction()
            return
        }

        let gesture = primaryHand.gesture
        let pinchCenter = primaryHand.pinchCenter
        let indexTip = primaryHand.indexTip
        let wrist = primaryHand.wrist

        // 2. Head Tracking (Robot nhìn theo bàn tay thật)
        if let character = characterNode, let wristPt = wrist, let arView = arView {
            if let raycastQuery = arView.raycastQuery(from: wristPt, allowing: .estimatedPlane, alignment: .horizontal),
               let result = arView.session.raycast(raycastQuery).first {
                let trans = result.worldTransform.columns.3
                character.lookAtHand(worldPoint: SCNVector3(trans.x, trans.y + 0.1, trans.z))
            }
        }

        // 3. Phản ứng chạm đầu (Poke / Touch Head Reaction)
        if let character = characterNode, let indexPt = indexTip, let arView = arView {
            let headWorldPos = SCNVector3(character.position.x, character.position.y + 0.12 * character.scale.y, character.position.z)
            let headScreen = arView.projectPoint(headWorldPos)
            let headScreen2D = CGPoint(x: CGFloat(headScreen.x), y: CGFloat(headScreen.y))
            let distToHead = hypot(indexPt.x - headScreen2D.x, indexPt.y - headScreen2D.y)

            if distToHead < 65.0 {
                character.pokeReaction()
            }
        }

        // 4. Hover Feedback
        if let character = characterNode, let pinch = pinchCenter, !isCharacterSelected, let arView = arView {
            let charScreen = arView.projectPoint(character.position)
            let char2D = CGPoint(x: CGFloat(charScreen.x), y: CGFloat(charScreen.y))
            let dist = hypot(pinch.x - char2D.x, pinch.y - char2D.y)

            if dist < 80.0 {
                if !isHovered {
                    isHovered = true
                    character.setHighlighted(true, isHoverOnly: true)
                }
            } else if isHovered {
                isHovered = false
                character.setHighlighted(false)
            }
        }

        // 5. Cử chỉ chữ V (Victory): Đổi chế độ Di chuyển ↔ Xoay
        if gesture == .victory && lastPrimaryGesture != .victory && (now - modeSwitchCooldown) > 0.8 {
            modeSwitchCooldown = now
            toggleInteractionMode()
            lastPrimaryGesture = gesture
            return
        }

        // 6. Nắm tay (Closed Fist): Dừng / Hủy thao tác
        if gesture == .fist {
            if lastPrimaryGesture != .fist {
                endInteraction()
                showNotification("Đã dừng và hủy thao tác.")
            }
            lastPrimaryGesture = gesture
            return
        }

        // 7. Xòe bàn tay (Open Palm): Triệu hồi / Đặt lại vị trí robot
        if gesture == .openPalm {
            if (!isCharacterPlaced || lastPrimaryGesture != .openPalm) && (now - lastSpawnTime) > spawnCooldown {
                lastSpawnTime = now
                let screenPoint = wrist ?? CGPoint(x: cachedViewportSize.width / 2.0, y: cachedViewportSize.height / 2.0)
                spawnOrMoveCharacter(at: screenPoint)
            }
            lastPrimaryGesture = gesture
            return
        }

        // 8. Chụm ngón tay (Pinch Grab & Move / Rotate)
        if gesture == .pinch, let pinchPoint = pinchCenter {
            handlePinchGesture(at: pinchPoint)
        } else if lastPrimaryGesture == .pinch && gesture != .pinch {
            endInteraction()
        }

        lastPrimaryGesture = gesture
    }

    // MARK: - Two-Hand Scaling
    private func handleTwoHandScaling(dist: CGFloat, character: CharacterNode) {
        if initialTwoHandDistance == nil {
            initialTwoHandDistance = dist
            initialCharacterScale = character.scale.x
            isScalingActive = true
            showNotification("🔍 Đang phóng to / thu nhỏ bằng 2 tay")
            return
        }

        guard let initialDist = initialTwoHandDistance, initialDist > 10 else { return }

        let ratio = Float(dist / initialDist)
        let targetScale = min(max(initialCharacterScale * ratio, 0.4), 2.0)

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.1
        character.scale = SCNVector3(targetScale, targetScale, targetScale)
        SCNTransaction.commit()

        self.currentScalePercent = Int(targetScale * 100)
    }

    // MARK: - Spawn / Reposition Character kèm Particle
    func spawnOrMoveCharacter(at screenPoint: CGPoint) {
        guard let arView = arView else { return }

        if let raycastQuery = arView.raycastQuery(from: screenPoint, allowing: .estimatedPlane, alignment: .horizontal),
           let hitResult = arView.session.raycast(raycastQuery).first {
            let worldTransform = hitResult.worldTransform
            let newPosition = SCNVector3(
                worldTransform.columns.3.x,
                worldTransform.columns.3.y,
                worldTransform.columns.3.z
            )

            if let oldAnchor = characterAnchor {
                arView.session.remove(anchor: oldAnchor)
            }
            let newAnchor = ARAnchor(name: "CharacterAnchor", transform: worldTransform)
            arView.session.add(anchor: newAnchor)
            self.characterAnchor = newAnchor

            if let existingChar = characterNode {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.4
                existingChar.position = newPosition
                SCNTransaction.commit()

                existingChar.setHeld(false)
                existingChar.triggerSummonEffect()
                existingChar.playAnimation(.wave)
            } else {
                let character = CharacterNode()
                character.position = newPosition
                arView.scene.rootNode.addChildNode(character)
                self.characterNode = character

                character.triggerSummonEffect()
                character.playAnimation(.wave)
                showNotification("Robot đã xuất hiện! Hãy chụm ngón để điều khiển.")
            }

            DispatchQueue.main.async {
                self.isCharacterPlaced = true
            }
        }
    }

    // MARK: - Node Hierarchy Traversal Helper
    private func isNodeDescendantOfCharacter(_ targetNode: SCNNode, character: CharacterNode) -> Bool {
        var currentNode: SCNNode? = targetNode
        while let node = currentNode {
            if node == character {
                return true
            }
            currentNode = node.parent
        }
        return false
    }

    // MARK: - Handle Pinch: Grab, Elevate, Move & Rotate
    private func handlePinchGesture(at pinchPoint: CGPoint) {
        guard let arView = arView, let character = characterNode else { return }

        if !isCharacterSelected {
            let charScreenPoint = arView.projectPoint(character.position)
            let char2D = CGPoint(x: CGFloat(charScreenPoint.x), y: CGFloat(charScreenPoint.y))
            let distance = hypot(pinchPoint.x - char2D.x, pinchPoint.y - char2D.y)

            let hitTestResults: [SCNHitTestResult] = arView.hitTest(
                pinchPoint,
                options: [SCNHitTestOption.searchMode: NSNumber(value: SCNHitTestSearchMode.all.rawValue)]
            )
            var isHit3D = false
            for hit in hitTestResults {
                if isNodeDescendantOfCharacter(hit.node, character: character) {
                    isHit3D = true
                    break
                }
            }

            if isHit3D || distance < 90.0 {
                isCharacterSelected = true
                isDraggingCharacter = true
                character.setHeld(true) // Nhấc bổng robot lên 12cm trong AR
                character.setHighlighted(true, isHoverOnly: false)
                lastPinchPoint = pinchPoint
                targetAngleY = character.eulerAngles.y
                showNotification("Đã cầm robot! Giữ chụm để \(interactionMode.rawValue).")
            }
            return
        }

        guard let prevPoint = lastPinchPoint else {
            lastPinchPoint = pinchPoint
            return
        }

        if interactionMode == .move {
            if let raycastQuery = arView.raycastQuery(from: pinchPoint, allowing: .estimatedPlane, alignment: .horizontal),
               let result = arView.session.raycast(raycastQuery).first {
                let targetPos = SCNVector3(
                    result.worldTransform.columns.3.x,
                    result.worldTransform.columns.3.y,
                    result.worldTransform.columns.3.z
                )

                let dx = targetPos.x - character.position.x
                let dz = targetPos.z - character.position.z
                if hypot(dx, dz) > 0.005 {
                    let angle = atan2(dx, dz)
                    character.eulerAngles.y = angle
                    character.playAnimation(.walk)
                }

                character.position = SCNVector3(
                    character.position.x + (targetPos.x - character.position.x) * 0.4,
                    targetPos.y,
                    character.position.z + (targetPos.z - character.position.z) * 0.4
                )
            }
        } else if interactionMode == .rotate {
            let deltaX = Float(pinchPoint.x - prevPoint.x)
            let sensitivity: Float = 0.015
            let clampedDelta = min(max(deltaX * sensitivity, -maxAngularVelocity), maxAngularVelocity)
            character.eulerAngles.y += clampedDelta
        }

        lastPinchPoint = pinchPoint
    }

    // MARK: - End Interaction (Hạ xuống sàn êm ái & Chống Teleport)
    private func endInteraction() {
        if isDraggingCharacter {
            isDraggingCharacter = false
            characterNode?.setHeld(false) // Hạ cánh xuống sàn
        }

        // Cập nhật lại ARAnchor cố định tại vị trí mặt phẳng AR mới
        if let character = characterNode, let arView = arView {
            if let oldAnchor = characterAnchor {
                arView.session.remove(anchor: oldAnchor)
            }
            var newTransform = matrix_identity_float4x4
            newTransform.columns.3 = simd_float4(character.position.x, character.position.y, character.position.z, 1.0)
            let newAnchor = ARAnchor(name: "CharacterAnchor", transform: newTransform)
            arView.session.add(anchor: newAnchor)
            self.characterAnchor = newAnchor
        }

        isCharacterSelected = false
        isHovered = false
        isScalingActive = false
        characterNode?.setHighlighted(false)
        lastPinchPoint = nil
    }

    // MARK: - User Action Triggers
    func toggleInteractionMode() {
        interactionMode = (interactionMode == .move) ? .rotate : .move
        showNotification("Đã đổi sang chế độ: \(interactionMode.rawValue)")
    }

    func resetCharacterPosition() {
        guard let arView = arView else { return }
        let centerPoint = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        spawnOrMoveCharacter(at: centerPoint)
    }

    func triggerAnimationTest(_ anim: CharacterAnimationState) {
        characterNode?.playAnimation(anim)
    }

    private func showNotification(_ message: String) {
        DispatchQueue.main.async {
            self.notificationMessage = message
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                if self.notificationMessage == message {
                    self.notificationMessage = nil
                }
            }
        }
    }

    // MARK: - Legacy Debug Function (Tạo khối lập phương gốc)
    func performLegacyAttachMesh() {
        guard let arView = arView else { return }
        legacyOperationManager.performOperation { [weak self] in
            self?.attachLegacyMeshToScene(in: arView)
        }
    }

    private func attachLegacyMeshToScene(in arView: ARSCNView) {
        let boxGeometry = SCNBox(width: 0.1, height: 0.1, length: 0.1, chamferRadius: 0.005)
        let material = SCNMaterial()
        material.diffuse.contents = UIColor.systemRed
        material.roughness.contents = 0.2
        material.metalness.contents = 0.9
        boxGeometry.materials = [material]

        let boxNode = SCNNode(geometry: boxGeometry)
        let screenCenter = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)

        if let raycastQuery = arView.raycastQuery(from: screenCenter, allowing: .estimatedPlane, alignment: .any),
           let hitResult = arView.session.raycast(raycastQuery).first {
            let translation = hitResult.worldTransform.columns.3
            boxNode.position = SCNVector3(translation.x, translation.y, translation.z)
        } else {
            boxNode.position = SCNVector3(0, 0, -0.5)
        }

        arView.scene.rootNode.addChildNode(boxNode)
        showNotification("Đã tạo khối lập phương đỏ (Debug Mode)")
    }
}

// Giữ tương thích ngược
typealias SessionHandler = ARInteractionManager
