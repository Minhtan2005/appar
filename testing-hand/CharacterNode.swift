//
//  CharacterNode.swift
//  AR Hand Interaction
//

import UIKit
import SceneKit

final class CharacterNode: SCNNode {
    // MARK: - Properties
    private(set) var currentState: CharacterAnimationState = .idle
    private var isUsingCustomModel = false

    // Node hierarchy for procedural mascot
    private var bodyContainer = SCNNode()
    private var elevationNode = SCNNode() // Dành cho hiệu ứng nhấc bổng lên khỏi mặt bàn
    private var headNode = SCNNode()
    private var headPitchNode = SCNNode()
    private var torsoNode = SCNNode()
    private var leftArmNode = SCNNode()
    private var rightArmNode = SCNNode()
    private var leftLegNode = SCNNode()
    private var rightLegNode = SCNNode()

    // Eye LEDs
    private var leftEyeNode = SCNNode()
    private var rightEyeNode = SCNNode()

    // Selection Ring & Shadow
    private var selectionRingNode = SCNNode()
    private var shadowCatcherNode = SCNNode()
    private var contactShadowNode = SCNNode()

    // Head Tracking
    private var targetHeadYaw: Float = 0
    private var targetHeadPitch: Float = 0

    // Touch / Poke Reaction
    private var isReactingToTouch = false

    // MARK: - Initialization
    override init() {
        super.init()
        setupCharacter()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupCharacter()
    }

    // MARK: - Setup
    private func setupCharacter() {
        // Kiểm tra xem có file custom model (USDZ hoặc SCN) trong App Bundle không
        if let customModel = loadModelFromBundle(name: "character", extensions: ["usdz", "scn", "dae"]) {
            addChildNode(customModel)
            isUsingCustomModel = true
            setupSelectionRing()
            setupShadowCatcher()
            setupContactShadow()
            playAnimation(.idle)
            return
        }

        // Tạo Procedural 3D Droid Mascot hoàn chỉnh
        buildProceduralMascot()
        setupSelectionRing()
        setupShadowCatcher()
        setupContactShadow()
        playAnimation(.idle)
    }

    // MARK: - Custom Model Loader
    private func loadModelFromBundle(name: String, extensions: [String]) -> SCNNode? {
        for ext in extensions {
            if let url = Bundle.main.url(forResource: name, withExtension: ext) {
                if let scene = try? SCNScene(url: url, options: nil) {
                    let container = SCNNode()
                    for child in scene.rootNode.childNodes {
                        container.addChildNode(child)
                    }

                    let (minVec, maxVec) = container.boundingBox
                    let height = maxVec.y - minVec.y
                    if height > 0 {
                        let targetHeight: Float = 0.16
                        let scale = targetHeight / height
                        container.scale = SCNVector3(scale, scale, scale)

                        container.pivot = SCNMatrix4MakeTranslation(
                            (maxVec.x + minVec.x) / 2.0,
                            minVec.y,
                            (maxVec.z + minVec.z) / 2.0
                        )
                    }
                    return container
                }
            }
        }
        return nil
    }

    // MARK: - Procedural 3D Mascot Construction
    private func buildProceduralMascot() {
        addChildNode(bodyContainer)
        bodyContainer.addChildNode(elevationNode)

        // Palette Màu sắc PBR cao cấp
        let primaryColor = UIColor(red: 0.10, green: 0.65, blue: 0.90, alpha: 1.0) // Cyan
        let secondaryColor = UIColor(red: 0.95, green: 0.95, blue: 0.98, alpha: 1.0) // Trắng sữa
        let darkColor = UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1.0) // Xám đen visor
        let eyeGlowColor = UIColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 1.0) // Xanh Neon phát sáng

        func makeMaterial(color: UIColor, roughness: CGFloat = 0.22, metalness: CGFloat = 0.35) -> SCNMaterial {
            let mat = SCNMaterial()
            mat.lightingModel = .physicallyBased
            mat.diffuse.contents = color
            mat.roughness.contents = roughness
            mat.metalness.contents = metalness
            return mat
        }

        let primaryMat = makeMaterial(color: primaryColor, roughness: 0.18, metalness: 0.45)
        let whiteMat = makeMaterial(color: secondaryColor, roughness: 0.22, metalness: 0.15)
        let visorMat = makeMaterial(color: darkColor, roughness: 0.08, metalness: 0.85)

        let glowMat = SCNMaterial()
        glowMat.lightingModel = .constant
        glowMat.diffuse.contents = eyeGlowColor
        glowMat.emission.contents = eyeGlowColor

        // 1. Chân (Legs)
        let legGeo = SCNCapsule(capRadius: 0.012, height: 0.035)
        legGeo.materials = [whiteMat]

        leftLegNode = SCNNode(geometry: legGeo)
        leftLegNode.position = SCNVector3(-0.025, 0.02, 0)
        elevationNode.addChildNode(leftLegNode)

        rightLegNode = SCNNode(geometry: legGeo)
        rightLegNode.position = SCNVector3(0.025, 0.02, 0)
        elevationNode.addChildNode(rightLegNode)

        // 2. Thân (Torso)
        let torsoGeo = SCNCapsule(capRadius: 0.032, height: 0.065)
        torsoGeo.materials = [primaryMat]
        torsoNode = SCNNode(geometry: torsoGeo)
        torsoNode.position = SCNVector3(0, 0.065, 0)
        elevationNode.addChildNode(torsoNode)

        // Vòng ngực trang trí
        let chestBadgeGeo = SCNCylinder(radius: 0.012, height: 0.003)
        chestBadgeGeo.materials = [glowMat]
        let chestBadge = SCNNode(geometry: chestBadgeGeo)
        chestBadge.position = SCNVector3(0, 0.07, 0.033)
        chestBadge.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        elevationNode.addChildNode(chestBadge)

        // 3. Hai tay (Arms)
        let armGeo = SCNCapsule(capRadius: 0.01, height: 0.045)
        armGeo.materials = [whiteMat]

        leftArmNode = SCNNode(geometry: armGeo)
        leftArmNode.pivot = SCNMatrix4MakeTranslation(0, 0.02, 0)
        leftArmNode.position = SCNVector3(-0.048, 0.075, 0)
        elevationNode.addChildNode(leftArmNode)

        rightArmNode = SCNNode(geometry: armGeo)
        rightArmNode.pivot = SCNMatrix4MakeTranslation(0, 0.02, 0)
        rightArmNode.position = SCNVector3(0.048, 0.075, 0)
        elevationNode.addChildNode(rightArmNode)

        // 4. Đầu & Visor (Có phân cấp Yaw và Pitch)
        headNode.position = SCNVector3(0, 0.12, 0)
        elevationNode.addChildNode(headNode)
        headNode.addChildNode(headPitchNode)

        let headGeo = SCNSphere(radius: 0.035)
        headGeo.materials = [whiteMat]
        let headMesh = SCNNode(geometry: headGeo)
        headPitchNode.addChildNode(headMesh)

        // Visor
        let visorGeo = SCNSphere(radius: 0.031)
        visorGeo.materials = [visorMat]
        let visorNode = SCNNode(geometry: visorGeo)
        visorNode.position = SCNVector3(0, 0, 0.015)
        visorNode.scale = SCNVector3(1.0, 0.65, 0.7)
        headPitchNode.addChildNode(visorNode)

        // 2 Mắt LED
        let eyeGeo = SCNSphere(radius: 0.005)
        eyeGeo.materials = [glowMat]

        leftEyeNode = SCNNode(geometry: eyeGeo)
        leftEyeNode.position = SCNVector3(-0.012, 0.002, 0.035)
        headPitchNode.addChildNode(leftEyeNode)

        rightEyeNode = SCNNode(geometry: eyeGeo)
        rightEyeNode.position = SCNVector3(0.012, 0.002, 0.035)
        headPitchNode.addChildNode(rightEyeNode)

        // Ăng-ten
        let antennaBaseGeo = SCNCylinder(radius: 0.003, height: 0.018)
        antennaBaseGeo.materials = [whiteMat]
        let antennaBase = SCNNode(geometry: antennaBaseGeo)
        antennaBase.position = SCNVector3(0, 0.04, 0)
        headPitchNode.addChildNode(antennaBase)

        let antennaTipGeo = SCNSphere(radius: 0.006)
        antennaTipGeo.materials = [glowMat]
        let antennaTip = SCNNode(geometry: antennaTipGeo)
        antennaTip.position = SCNVector3(0, 0.052, 0)
        headPitchNode.addChildNode(antennaTip)
    }

    // MARK: - Selection Ring & Shadows
    private func setupSelectionRing() {
        let ringGeo = SCNTorus(ringRadius: 0.08, pipeRadius: 0.003)
        let ringMat = SCNMaterial()
        ringMat.lightingModel = .constant
        ringMat.diffuse.contents = UIColor(red: 0.0, green: 1.0, blue: 0.5, alpha: 0.8)
        ringGeo.materials = [ringMat]

        selectionRingNode = SCNNode(geometry: ringGeo)
        selectionRingNode.position = SCNVector3(0, 0.002, 0)
        selectionRingNode.opacity = 0.0
        addChildNode(selectionRingNode)

        let rotateAction = SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 3.0)
        selectionRingNode.runAction(SCNAction.repeatForever(rotateAction))
    }

    private func setupContactShadow() {
        // Đĩa Contact Shadow mềm mại tiếp xúc mặt bàn
        let discGeo = SCNCylinder(radius: 0.07, height: 0.0005)
        let discMat = SCNMaterial()
        discMat.lightingModel = .constant
        discMat.diffuse.contents = UIColor.black.withAlphaComponent(0.4)
        discGeo.materials = [discMat]

        contactShadowNode = SCNNode(geometry: discGeo)
        contactShadowNode.position = SCNVector3(0, 0.001, 0)
        addChildNode(contactShadowNode)
    }

    private func setupShadowCatcher() {
        let planeGeo = SCNPlane(width: 0.8, height: 0.8)
        let shadowMat = SCNMaterial()
        shadowMat.lightingModel = .physicallyBased
        shadowMat.colorBufferWriteMask = []
        shadowMat.writesToDepthBuffer = true
        planeGeo.materials = [shadowMat]

        shadowCatcherNode = SCNNode(geometry: planeGeo)
        shadowCatcherNode.position = SCNVector3(0, 0.0005, 0)
        shadowCatcherNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        shadowCatcherNode.castsShadow = false
        addChildNode(shadowCatcherNode)
    }

    // MARK: - Pinch Grab Elevation & Landing Physics
    func setHeld(_ isHeld: Bool) {
        if isHeld {
            // Nhấc bổng robot lên 12cm trong AR
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.3
            elevationNode.position.y = 0.12
            contactShadowNode.opacity = 0.2
            contactShadowNode.scale = SCNVector3(1.3, 1.0, 1.3)
            SCNTransaction.commit()

            playAnimation(.held)
        } else {
            // Hạ cánh êm ái xuống sàn (Landing bounce)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.25
            elevationNode.position.y = 0.0
            contactShadowNode.opacity = 1.0
            contactShadowNode.scale = SCNVector3(1.0, 1.0, 1.0)
            SCNTransaction.commit()

            playAnimation(.idle)
        }
    }

    // MARK: - Highlight & Hover State
    func setHighlighted(_ isHighlighted: Bool, isHoverOnly: Bool = false, animated: Bool = true) {
        let targetOpacity: CGFloat = isHighlighted ? (isHoverOnly ? 0.4 : 1.0) : 0.0
        let targetScale: CGFloat = isHighlighted ? (isHoverOnly ? 0.95 : 1.1) : 0.8
        let color = isHoverOnly ? UIColor.systemCyan : UIColor(red: 0.0, green: 1.0, blue: 0.5, alpha: 0.9)

        selectionRingNode.geometry?.firstMaterial?.diffuse.contents = color

        if animated {
            let fade = SCNAction.fadeOpacity(to: targetOpacity, duration: 0.2)
            let scale = SCNAction.scale(to: targetScale, duration: 0.2)
            selectionRingNode.runAction(SCNAction.group([fade, scale]))
        } else {
            selectionRingNode.opacity = targetOpacity
            let floatScale = Float(targetScale)
            selectionRingNode.scale = SCNVector3(floatScale, floatScale, floatScale)
        }
    }

    // MARK: - Head Tracking (Nhìn theo bàn tay thật)
    func lookAtHand(worldPoint: SCNVector3) {
        let dx = worldPoint.x - self.position.x
        let dy = worldPoint.y - (self.position.y + 0.12)
        let dz = worldPoint.z - self.position.z

        let maxYaw: Float = 0.75  // ~43 độ
        let maxPitch: Float = 0.45 // ~25 độ

        let yaw = atan2(dx, dz) - self.eulerAngles.y
        let pitch = -atan2(dy, hypot(dx, dz))

        let clampedYaw = min(max(yaw, -maxYaw), maxYaw)
        let clampedPitch = min(max(pitch, -maxPitch), maxPitch)

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.15
        headNode.eulerAngles.y = clampedYaw
        headPitchNode.eulerAngles.x = clampedPitch
        SCNTransaction.commit()
    }

    // MARK: - Poke / Touch Reaction (Phản ứng khi chọc đầu robot)
    func pokeReaction() {
        guard !isReactingToTouch else { return }
        isReactingToTouch = true

        // Ngả người ra sau nhún nhảy ngạc nhiên
        let leanBack = SCNAction.rotateTo(x: -0.3, y: 0, z: 0, duration: 0.15)
        let leanFwd = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.2)
        torsoNode.runAction(SCNAction.sequence([leanBack, leanFwd]))

        // Mắt LED chớp sáng nhanh thích thú
        let blinkDim = SCNAction.run { [weak self] _ in
            self?.leftEyeNode.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.0, green: 0.4, blue: 0.3, alpha: 1.0)
            self?.rightEyeNode.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.0, green: 0.4, blue: 0.3, alpha: 1.0)
        }
        let blinkBright = SCNAction.run { [weak self] _ in
            self?.leftEyeNode.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 1.0)
            self?.rightEyeNode.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 1.0)
        }

        let blinkSequence = SCNAction.sequence([
            blinkDim, SCNAction.wait(duration: 0.1),
            blinkBright, SCNAction.wait(duration: 0.1),
            blinkDim, SCNAction.wait(duration: 0.1),
            blinkBright,
            SCNAction.run { [weak self] _ in
                self?.isReactingToTouch = false
            }
        ])

        runAction(blinkSequence)
    }

    // MARK: - Summon Particle Burst
    func triggerSummonEffect() {
        let particles = SCNParticleSystem()
        particles.loops = false
        particles.birthRate = 200
        particles.emissionDuration = 0.35
        particles.particleLifeSpan = 0.8
        particles.particleColor = UIColor(red: 0.0, green: 1.0, blue: 0.8, alpha: 0.9)
        particles.particleSize = 0.008
        particles.emitterShape = SCNCylinder(radius: 0.08, height: 0.01)
        particles.spreadingAngle = 45
        particles.speedFactor = 0.3
        addParticleSystem(particles)
    }

    // MARK: - Animation System
    func playAnimation(_ state: CharacterAnimationState) {
        guard state != currentState || state == .jump || state == .wave || state == .held else { return }
        currentState = state

        if isUsingCustomModel {
            return
        }

        headNode.removeAllActions()
        headPitchNode.removeAllActions()
        torsoNode.removeAllActions()
        leftArmNode.removeAllActions()
        rightArmNode.removeAllActions()
        leftLegNode.removeAllActions()
        rightLegNode.removeAllActions()
        elevationNode.removeAllActions()

        switch state {
        case .idle:
            playIdleAnimation()
        case .walk:
            playWalkAnimation()
        case .jump:
            playJumpAnimation()
        case .wave:
            playWaveAnimation()
        case .held:
            playHeldAnimation()
        }
    }

    private func playIdleAnimation() {
        let breatheUp = SCNAction.moveBy(x: 0, y: 0.004, z: 0, duration: 1.2)
        breatheUp.timingMode = .easeInEaseOut
        let breatheDown = breatheUp.reversed()
        torsoNode.runAction(SCNAction.repeatForever(SCNAction.sequence([breatheUp, breatheDown])))

        let armSwayFwd = SCNAction.rotateTo(x: 0.1, y: 0, z: -0.05, duration: 1.2)
        let armSwayBack = SCNAction.rotateTo(x: -0.1, y: 0, z: 0.05, duration: 1.2)
        leftArmNode.runAction(SCNAction.repeatForever(SCNAction.sequence([armSwayFwd, armSwayBack])))
        rightArmNode.runAction(SCNAction.repeatForever(SCNAction.sequence([armSwayBack, armSwayFwd])))

        leftLegNode.runAction(SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.2))
        rightLegNode.runAction(SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.2))
    }

    private func playHeldAnimation() {
        // Biểu cảm khi bị cầm nhấc: 2 chân co lên đung đưa, 2 tay giang ra giữ thăng bằng
        let legDangleFwd = SCNAction.rotateTo(x: 0.45, y: 0, z: 0, duration: 0.35)
        let legDangleBack = SCNAction.rotateTo(x: 0.25, y: 0, z: 0, duration: 0.35)
        leftLegNode.runAction(SCNAction.repeatForever(SCNAction.sequence([legDangleFwd, legDangleBack])))
        rightLegNode.runAction(SCNAction.repeatForever(SCNAction.sequence([legDangleBack, legDangleFwd])))

        let armFlapLeft = SCNAction.rotateTo(x: 0.2, y: 0, z: -0.6, duration: 0.3)
        let armFlapRight = SCNAction.rotateTo(x: 0.2, y: 0, z: 0.6, duration: 0.3)
        leftArmNode.runAction(armFlapLeft)
        rightArmNode.runAction(armFlapRight)
    }

    private func playWalkAnimation() {
        let stepDuration: TimeInterval = 0.22

        let legLeftFwd = SCNAction.rotateTo(x: 0.5, y: 0, z: 0, duration: stepDuration)
        let legLeftBack = SCNAction.rotateTo(x: -0.5, y: 0, z: 0, duration: stepDuration)
        leftLegNode.runAction(SCNAction.repeatForever(SCNAction.sequence([legLeftFwd, legLeftBack])))

        let legRightFwd = SCNAction.rotateTo(x: -0.5, y: 0, z: 0, duration: stepDuration)
        let legRightBack = SCNAction.rotateTo(x: 0.5, y: 0, z: 0, duration: stepDuration)
        rightLegNode.runAction(SCNAction.repeatForever(SCNAction.sequence([legRightFwd, legRightBack])))

        let armLeftFwd = SCNAction.rotateTo(x: -0.6, y: 0, z: 0, duration: stepDuration)
        let armLeftBack = SCNAction.rotateTo(x: 0.6, y: 0, z: 0, duration: stepDuration)
        leftArmNode.runAction(SCNAction.repeatForever(SCNAction.sequence([armLeftFwd, armLeftBack])))

        let armRightFwd = SCNAction.rotateTo(x: 0.6, y: 0, z: 0, duration: stepDuration)
        let armRightBack = SCNAction.rotateTo(x: -0.6, y: 0, z: 0, duration: stepDuration)
        rightArmNode.runAction(SCNAction.repeatForever(SCNAction.sequence([armRightFwd, armRightBack])))
    }

    private func playJumpAnimation() {
        let crouch = SCNAction.scale(to: 0.85, duration: 0.12)
        let jumpUp = SCNAction.moveBy(x: 0, y: 0.12, z: 0, duration: 0.25)
        jumpUp.timingMode = .easeOut
        let stretch = SCNAction.scale(to: 1.1, duration: 0.15)
        let spin = SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 0.5)

        let fallDown = SCNAction.moveBy(x: 0, y: -0.12, z: 0, duration: 0.22)
        fallDown.timingMode = .easeIn
        let landSquash = SCNAction.scale(to: 0.9, duration: 0.1)
        let recover = SCNAction.scale(to: 1.0, duration: 0.15)

        let jumpGroup = SCNAction.group([jumpUp, stretch, spin])
        let sequence = SCNAction.sequence([
            crouch,
            jumpGroup,
            fallDown,
            landSquash,
            recover,
            SCNAction.run { [weak self] _ in
                self?.playAnimation(.idle)
            }
        ])

        elevationNode.runAction(sequence)
    }

    private func playWaveAnimation() {
        let raiseArm = SCNAction.rotateTo(x: CGFloat.pi * 0.85, y: 0, z: -0.3, duration: 0.25)
        let waveLeft = SCNAction.rotateTo(x: CGFloat.pi * 0.85, y: 0.3, z: -0.6, duration: 0.15)
        let waveRight = SCNAction.rotateTo(x: CGFloat.pi * 0.85, y: -0.3, z: -0.1, duration: 0.15)
        let lowerArm = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.25)

        let waveLoop = SCNAction.repeat(SCNAction.sequence([waveLeft, waveRight]), count: 3)
        let fullWave = SCNAction.sequence([
            raiseArm,
            waveLoop,
            lowerArm,
            SCNAction.run { [weak self] _ in
                self?.playAnimation(.idle)
            }
        ])

        rightArmNode.runAction(fullWave)
    }
}
