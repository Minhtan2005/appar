//
//  HandLandmarkOverlayView.swift
//  AR Hand Interaction
//

import SwiftUI

struct HandLandmarkOverlayView: View {
    let hands: [HandData]
    let isDebugMode: Bool

    var body: some View {
        Canvas { context, size in
            guard !hands.isEmpty else { return }

            func drawBone(from: CGPoint?, to: CGPoint?, color: Color, lineWidth: CGFloat = 2.5) {
                guard let p1 = from, let p2 = to else { return }
                var path = Path()
                path.move(to: p1)
                path.addLine(to: p2)
                context.stroke(path, with: .color(color), lineWidth: lineWidth)
            }

            func drawFingerChain(_ points: [CGPoint], color: Color) {
                guard points.count >= 2 else { return }
                for i in 0..<(points.count - 1) {
                    drawBone(from: points[i], to: points[i + 1], color: color)
                }
            }

            for (idx, hand) in hands.enumerated() {
                let landmarks = hand.landmarks
                guard landmarks.confidence > 0.2 else { continue }
                let baseColor: Color = (idx == 0) ? .green : .cyan

                // Vẽ xương nối từ cổ tay tới các ngón tay
                if let wrist = landmarks.wrist {
                    drawBone(from: wrist, to: landmarks.thumbPoints.first, color: baseColor.opacity(0.8))
                    drawBone(from: wrist, to: landmarks.indexPoints.first, color: baseColor.opacity(0.8))
                    drawBone(from: wrist, to: landmarks.middlePoints.first, color: baseColor.opacity(0.8))
                    drawBone(from: wrist, to: landmarks.ringPoints.first, color: baseColor.opacity(0.8))
                    drawBone(from: wrist, to: landmarks.littlePoints.first, color: baseColor.opacity(0.8))

                    let wristRect = CGRect(x: wrist.x - 6, y: wrist.y - 6, width: 12, height: 12)
                    context.fill(Path(ellipseIn: wristRect), with: .color(baseColor))
                }

                // Vẽ các đốt ngón tay
                drawFingerChain(landmarks.thumbPoints, color: .orange)
                drawFingerChain(landmarks.indexPoints, color: baseColor)
                drawFingerChain(landmarks.middlePoints, color: .yellow)
                drawFingerChain(landmarks.ringPoints, color: .purple)
                drawFingerChain(landmarks.littlePoints, color: .pink)

                // Vẽ các khớp tròn
                let allPoints = [landmarks.wrist].compactMap { $0 }
                    + landmarks.thumbPoints
                    + landmarks.indexPoints
                    + landmarks.middlePoints
                    + landmarks.ringPoints
                    + landmarks.littlePoints

                for pt in allPoints {
                    let rect = CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                    context.stroke(Path(ellipseIn: rect), with: .color(.black.opacity(0.4)), lineWidth: 1)
                }

                // Điểm Pinch Center phát sáng
                if let pinch = hand.pinchCenter {
                    let glowRect = CGRect(x: pinch.x - 14, y: pinch.y - 14, width: 28, height: 28)
                    context.stroke(Path(ellipseIn: glowRect), with: .color(baseColor), lineWidth: 3)

                    let centerRect = CGRect(x: pinch.x - 6, y: pinch.y - 6, width: 12, height: 12)
                    context.fill(Path(ellipseIn: centerRect), with: .color(.white))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
