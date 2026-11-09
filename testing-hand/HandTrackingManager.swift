//
//  HandTrackingManager.swift
//  AR Hand Interaction
//

import UIKit
import Vision
import ARKit

final class HandTrackingManager {
    // MARK: - Properties
    private let handPoseRequest: VNDetectHumanHandPoseRequest
    private let processingQueue = DispatchQueue(label: "com.arhand.vision.processing", qos: .userInteractive)
    private var isProcessing = false

    // Chế độ lật gương (Mirror Mode)
    var isMirrorMode: Bool = false

    // Quản lý lịch sử và debounce cho tối đa 2 bàn tay
    private class HandHistoryState {
        var previousPinchCenter: CGPoint?
        var gestureHistory: [HandGesture] = []
        var currentStableGesture: HandGesture = .none
        var lastGestureChangeTime: TimeInterval = 0
        var isPinchingActive: Bool = false
    }

    private var handStates: [HandHistoryState] = [HandHistoryState(), HandHistoryState()]
    private let historyCapacity = 5
    private let gestureCooldown: TimeInterval = 0.25 // Độ trễ chuyển cử chỉ mượt

    // Thống kê hiệu năng
    private(set) var lastInferenceLatencyMs: Int = 0

    // Callback
    var onHandsDetected: (([HandData], CGFloat?, Int) -> Void)?
    var onNoHandDetected: (() -> Void)?

    init() {
        handPoseRequest = VNDetectHumanHandPoseRequest()
        handPoseRequest.maximumHandCount = 2 // Nhận diện đồng thời 2 bàn tay (hỗ trợ Two-Hand Scaling)
    }

    // MARK: - Process ARFrame Pixel Buffer
    func processFrame(
        pixelBuffer: CVPixelBuffer,
        viewportSize: CGSize,
        displayTransform: CGAffineTransform? = nil
    ) {
        guard !isProcessing, viewportSize.width > 0, viewportSize.height > 0 else { return }
        isProcessing = true

        let pixelWidth = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let pixelHeight = CGFloat(CVPixelBufferGetHeight(pixelBuffer))

        processingQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.isProcessing = false }

            let startTime = CACurrentMediaTime()
            // Camera sau iPhone ở chiều dọc (Portrait): buffer là landscape right, truyền .right để Vision xoay đúng chiều thẳng đứng
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])

            do {
                try handler.perform([self.handPoseRequest])
                let latency = Int((CACurrentMediaTime() - startTime) * 1000)
                self.lastInferenceLatencyMs = latency

                guard let observations = self.handPoseRequest.results, !observations.isEmpty else {
                    DispatchQueue.main.async {
                        self.resetHistory()
                        self.onNoHandDetected?()
                    }
                    return
                }

                var detectedHands: [HandData] = []

                for (idx, observation) in observations.prefix(2).enumerated() {
                    let hState = self.handStates[idx]

                    let landmarks = self.extractLandmarks(
                        from: observation,
                        viewportSize: viewportSize,
                        pixelWidth: pixelWidth,
                        pixelHeight: pixelHeight,
                        hState: hState
                    )

                    let classifiedGesture = self.classifyGesture(observation: observation, landmarks: landmarks, hState: hState)
                    let stableGesture = self.filterGesture(classifiedGesture, hState: hState)

                    var hand = HandData()
                    hand.id = idx
                    hand.gesture = stableGesture
                    hand.landmarks = landmarks
                    hand.pinchCenter = landmarks.pinchCenter
                    hand.wrist = landmarks.wrist
                    hand.indexTip = landmarks.indexTip

                    detectedHands.append(hand)
                }

                // Tính khoảng cách giữa 2 bàn tay nếu phát hiện cả 2 tay
                var twoHandDistance: CGFloat? = nil
                if detectedHands.count >= 2 {
                    let p1 = detectedHands[0].pinchCenter ?? detectedHands[0].wrist
                    let p2 = detectedHands[1].pinchCenter ?? detectedHands[1].wrist
                    if let p1 = p1, let p2 = p2 {
                        twoHandDistance = hypot(p1.x - p2.x, p1.y - p2.y)
                    }
                }

                DispatchQueue.main.async {
                    self.onHandsDetected?(detectedHands, twoHandDistance, latency)
                }
            } catch {
                DispatchQueue.main.async {
                    self.resetHistory()
                    self.onNoHandDetected?()
                }
            }
        }
    }

    private func resetHistory() {
        for state in handStates {
            state.gestureHistory.removeAll()
            state.previousPinchCenter = nil
            state.currentStableGesture = .none
            state.isPinchingActive = false
        }
    }

    // MARK: - Landmark Extraction & Screen Coordinate Conversion
    private func extractLandmarks(
        from observation: VNHumanHandPoseObservation,
        viewportSize: CGSize,
        pixelWidth: CGFloat,
        pixelHeight: CGFloat,
        hState: HandHistoryState
    ) -> HandLandmarks {
        var landmarks = HandLandmarks()
        landmarks.confidence = observation.confidence

        func getScreenPoint(_ joint: VNHumanHandPoseObservation.JointName) -> CGPoint? {
            guard let point = try? observation.recognizedPoint(joint), point.confidence > 0.3 else {
                return nil
            }
            return convertVisionPointToScreen(
                point.location,
                viewportSize: viewportSize,
                pixelWidth: pixelWidth,
                pixelHeight: pixelHeight
            )
        }

        // Lưu normalized points cho Calibration Debug
        if let wPoint = try? observation.recognizedPoint(.wrist), wPoint.confidence > 0.25 {
            landmarks.normalizedWrist = wPoint.location
        }
        if let iPoint = try? observation.recognizedPoint(.indexTip), iPoint.confidence > 0.25 {
            landmarks.normalizedIndexTip = iPoint.location
        }
        if let tPoint = try? observation.recognizedPoint(.thumbTip), tPoint.confidence > 0.25 {
            landmarks.normalizedThumbTip = tPoint.location
        }

        // Wrist
        landmarks.wrist = getScreenPoint(.wrist)

        // Thumb
        let thumbJoints: [VNHumanHandPoseObservation.JointName] = [.thumbCMC, .thumbMP, .thumbIP, .thumbTip]
        landmarks.thumbPoints = thumbJoints.compactMap { getScreenPoint($0) }

        // Index
        let indexJoints: [VNHumanHandPoseObservation.JointName] = [.indexMCP, .indexPIP, .indexDIP, .indexTip]
        landmarks.indexPoints = indexJoints.compactMap { getScreenPoint($0) }

        // Middle
        let middleJoints: [VNHumanHandPoseObservation.JointName] = [.middleMCP, .middlePIP, .middleDIP, .middleTip]
        landmarks.middlePoints = middleJoints.compactMap { getScreenPoint($0) }

        // Ring
        let ringJoints: [VNHumanHandPoseObservation.JointName] = [.ringMCP, .ringPIP, .ringDIP, .ringTip]
        landmarks.ringPoints = ringJoints.compactMap { getScreenPoint($0) }

        // Little
        let littleJoints: [VNHumanHandPoseObservation.JointName] = [.littleMCP, .littlePIP, .littleDIP, .littleTip]
        landmarks.littlePoints = littleJoints.compactMap { getScreenPoint($0) }

        // Pinch Center (trung điểm ngón cái và ngón trỏ với bộ lọc EMA)
        if let thumbTip = landmarks.thumbPoints.last, let indexTip = landmarks.indexPoints.last {
            let rawCenter = CGPoint(x: (thumbTip.x + indexTip.x) / 2.0, y: (thumbTip.y + indexTip.y) / 2.0)
            
            if let prev = hState.previousPinchCenter {
                let alpha: CGFloat = 0.65
                let smoothX = alpha * rawCenter.x + (1 - alpha) * prev.x
                let smoothY = alpha * rawCenter.y + (1 - alpha) * prev.y
                let smoothed = CGPoint(x: smoothX, y: smoothY)
                landmarks.pinchCenter = smoothed
                hState.previousPinchCenter = smoothed
            } else {
                landmarks.pinchCenter = rawCenter
                hState.previousPinchCenter = rawCenter
            }
        }

        return landmarks
    }

    /// Chuyển đổi tọa độ Vision (chuẩn hóa 0-1, gốc tọa độ dưới-trái) sang tọa độ màn hình thực tế (Aspect Fill)
    private func convertVisionPointToScreen(
        _ normalizedPoint: CGPoint,
        viewportSize: CGSize,
        pixelWidth: CGFloat,
        pixelHeight: CGFloat
    ) -> CGPoint {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return .zero }

        // Tỉ lệ khung hình camera ở chiều dọc Portrait (ví dụ 1440 / 1920 = 0.75)
        let camAspect = (pixelWidth > 0 && pixelHeight > 0) ? (pixelHeight / pixelWidth) : (3.0 / 4.0)
        let screenAspect = viewportSize.width / viewportSize.height

        var renderWidth: CGFloat = 0
        var renderHeight: CGFloat = 0
        var offsetX: CGFloat = 0
        var offsetY: CGFloat = 0

        if screenAspect < camAspect {
            // Màn hình iPhone (dài hơn tỉ lệ 3:4) -> Khớp theo chiều cao, cắt bớt 2 bên trái/phải đều nhau
            renderHeight = viewportSize.height
            renderWidth = viewportSize.height * camAspect
            offsetX = (viewportSize.width - renderWidth) / 2.0
            offsetY = 0.0
        } else {
            // Màn hình iPad -> Khớp theo chiều rộng, cắt bớt trên/dưới
            renderWidth = viewportSize.width
            renderHeight = viewportSize.width / camAspect
            offsetX = 0.0
            offsetY = (viewportSize.height - renderHeight) / 2.0
        }

        // Vision có gốc tọa độ ở dưới-trái: lật Y để khớp với hệ tọa độ UIKit (gốc trên-trái)
        let normX = normalizedPoint.x
        let normY = 1.0 - normalizedPoint.y

        let screenX = normX * renderWidth + offsetX
        let screenY = normY * renderHeight + offsetY

        if isMirrorMode {
            return CGPoint(x: viewportSize.width - screenX, y: screenY)
        } else {
            return CGPoint(x: screenX, y: screenY)
        }
    }

    // MARK: - Gesture Classifier kèm Hysteresis & Palm Scale Normalization
    private func classifyGesture(
        observation: VNHumanHandPoseObservation,
        landmarks: HandLandmarks,
        hState: HandHistoryState
    ) -> HandGesture {
        guard let wrist = try? observation.recognizedPoint(.wrist), wrist.confidence > 0.2,
              let thumbTip = try? observation.recognizedPoint(.thumbTip),
              let indexTip = try? observation.recognizedPoint(.indexTip),
              let middleTip = try? observation.recognizedPoint(.middleTip),
              let ringTip = try? observation.recognizedPoint(.ringTip),
              let littleTip = try? observation.recognizedPoint(.littleTip),
              let indexPIP = try? observation.recognizedPoint(.indexPIP),
              let middlePIP = try? observation.recognizedPoint(.middlePIP),
              let ringPIP = try? observation.recognizedPoint(.ringPIP),
              let littlePIP = try? observation.recognizedPoint(.littlePIP) else {
            return .none
        }

        // 1. Pinch Detection với Hysteresis & Chuẩn hóa theo kích thước bàn tay
        if thumbTip.confidence > 0.25, indexTip.confidence > 0.25 {
            let rawDistance = hypot(thumbTip.location.x - indexTip.location.x, thumbTip.location.y - indexTip.location.y)
            let indexMCP = try? observation.recognizedPoint(.indexMCP)
            let palmScale: CGFloat
            if let mcp = indexMCP, mcp.confidence > 0.2 {
                palmScale = max(hypot(mcp.location.x - wrist.location.x, mcp.location.y - wrist.location.y), 0.08)
            } else {
                palmScale = 0.2
            }
            let normalizedDistance = rawDistance / palmScale

            if hState.isPinchingActive {
                // Duy trì Pinch (ngưỡng nới lỏng để chống rung ngón tay)
                if normalizedDistance < 0.46 || rawDistance < 0.095 {
                    return .pinch
                } else {
                    hState.isPinchingActive = false
                }
            } else {
                // Bắt đầu Pinch (ngưỡng chặt chẽ)
                if normalizedDistance < 0.34 || rawDistance < 0.075 {
                    hState.isPinchingActive = true
                    return .pinch
                }
            }
        }

        func isFingerExtended(tip: VNRecognizedPoint, pip: VNRecognizedPoint) -> Bool {
            let distTipToWrist = hypot(tip.location.x - wrist.location.x, tip.location.y - wrist.location.y)
            let distPipToWrist = hypot(pip.location.x - wrist.location.x, pip.location.y - wrist.location.y)
            return distTipToWrist > (distPipToWrist * 1.15)
        }

        let isIndexExtended = isFingerExtended(tip: indexTip, pip: indexPIP)
        let isMiddleExtended = isFingerExtended(tip: middleTip, pip: middlePIP)
        let isRingExtended = isFingerExtended(tip: ringTip, pip: ringPIP)
        let isLittleExtended = isFingerExtended(tip: littleTip, pip: littlePIP)

        // 2. Victory: Ngón trỏ & giữa duỗi, áp út & út gập
        if isIndexExtended && isMiddleExtended && !isRingExtended && !isLittleExtended {
            let tipSeparation = hypot(indexTip.location.x - middleTip.location.x, indexTip.location.y - middleTip.location.y)
            if tipSeparation > 0.03 {
                return .victory
            }
        }

        // 3. Closed Fist: Cả 4 ngón đều gập lại về lòng bàn tay
        if !isIndexExtended && !isMiddleExtended && !isRingExtended && !isLittleExtended {
            return .fist
        }

        // 4. Open Palm: Cả 4 ngón dài đều duỗi thẳng, xòe rộng
        if isIndexExtended && isMiddleExtended && isRingExtended && isLittleExtended {
            let thumbDistance = hypot(thumbTip.location.x - wrist.location.x, thumbTip.location.y - wrist.location.y)
            if thumbDistance > 0.17 {
                return .openPalm
            }
        }

        return .none
    }

    // MARK: - Gesture Temporal Filter (Debounce)
    private func filterGesture(_ currentGesture: HandGesture, hState: HandHistoryState) -> HandGesture {
        hState.gestureHistory.append(currentGesture)
        if hState.gestureHistory.count > historyCapacity {
            hState.gestureHistory.removeFirst()
        }

        var counts: [HandGesture: Int] = [:]
        for g in hState.gestureHistory {
            counts[g, default: 0] += 1
        }

        if let dominant = counts.max(by: { $0.value < $1.value }), dominant.value >= 3 {
            let candidate = dominant.key
            if candidate != hState.currentStableGesture {
                let now = CACurrentMediaTime()
                if now - hState.lastGestureChangeTime >= gestureCooldown {
                    hState.currentStableGesture = candidate
                    hState.lastGestureChangeTime = now
                }
            }
        }

        return hState.currentStableGesture
    }
}
