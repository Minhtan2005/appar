//
//  HandGestureModels.swift
//  AR Hand Interaction
//

import UIKit
import SceneKit
import Vision

// MARK: - Hand Gesture Types
enum HandGesture: String, CaseIterable {
    case none = "Không có"
    case openPalm = "Xòe bàn tay"
    case pinch = "Chụm 2 ngón (Pinch)"
    case victory = "Cử chỉ chữ V (Peace)"
    case fist = "Nắm tay (Fist)"

    var icon: String {
        switch self {
        case .none: return "hand.raised.slash"
        case .openPalm: return "hand.raised.fill"
        case .pinch: return "hand.pinch"
        case .victory: return "hand.peace"
        case .fist: return "hand.raised.slash.fill"
        }
    }

    var instructionText: String {
        switch self {
        case .none:
            return "Đưa bàn tay trước camera sau"
        case .openPalm:
            return "👋 Xòe tay: Triệu hồi / Đặt lại nhân vật"
        case .pinch:
            return "👌 Chụm ngón: Cầm nhấc & Di chuyển / Xoay"
        case .victory:
            return "✌️ Chữ V: Đổi chế độ Di chuyển ↔ Xoay"
        case .fist:
            return "✊ Nắm tay: Dừng / Hủy thao tác"
        }
    }
}

// MARK: - Interaction Mode
enum InteractionMode: String {
    case move = "Di chuyển"
    case rotate = "Xoay 360°"

    var icon: String {
        switch self {
        case .move: return "arrow.up.and.down.and.arrow.left.and.right"
        case .rotate: return "arrow.triangle.2.circlepath"
        }
    }
}

// MARK: - AR Tracking State Display
enum ARTrackingStatus {
    case notAvailable
    case initializing
    case excessiveMotion
    case insufficientFeatures
    case normal
    case relocalizing

    var description: String {
        switch self {
        case .notAvailable:
            return "AR không khả dụng"
        case .initializing:
            return "Đang quét môi trường xung quanh..."
        case .excessiveMotion:
            return "Điện thoại di chuyển quá nhanh"
        case .insufficientFeatures:
            return "Không gian thiếu ánh sáng hoặc đặc trưng"
        case .normal:
            return "AR sẵn sàng"
        case .relocalizing:
            return "Đang định vị lại vị trí..."
        }
    }

    var color: UIColor {
        switch self {
        case .normal:
            return .systemGreen
        case .initializing, .relocalizing:
            return .systemYellow
        case .excessiveMotion, .insufficientFeatures:
            return .systemOrange
        case .notAvailable:
            return .systemRed
        }
    }
}

// MARK: - Character Animation States
enum CharacterAnimationState: String, CaseIterable {
    case idle = "Nghỉ (Idle)"
    case walk = "Bước đi (Walk)"
    case jump = "Nhảy (Jump)"
    case wave = "Vẫy chào (Wave)"
    case held = "Bị nhấc (Held)"

    var icon: String {
        switch self {
        case .idle: return "figure.stand"
        case .walk: return "figure.walk"
        case .jump: return "figure.run"
        case .wave: return "figure.wave"
        case .held: return "figure.fall"
        }
    }
}

// MARK: - Hand Landmark Data (for Debug Visualization)
struct HandLandmarks {
    var wrist: CGPoint?
    var thumbPoints: [CGPoint] = []
    var indexPoints: [CGPoint] = []
    var middlePoints: [CGPoint] = []
    var ringPoints: [CGPoint] = []
    var littlePoints: [CGPoint] = []
    
    var pinchCenter: CGPoint?
    var indexTip: CGPoint? {
        return indexPoints.last
    }
    var thumbTip: CGPoint? {
        return thumbPoints.last
    }
    var normalizedWrist: CGPoint?
    var normalizedIndexTip: CGPoint?
    var normalizedThumbTip: CGPoint?
    
    var rawGesture: HandGesture = .none
    var confidence: Float = 0.0
}

// MARK: - Individual Hand Tracking Data (hỗ trợ 2 bàn tay)
struct HandData {
    var id: Int = 0
    var gesture: HandGesture = .none
    var landmarks: HandLandmarks = HandLandmarks()
    var pinchCenter: CGPoint?
    var wrist: CGPoint?
    var indexTip: CGPoint?
}
