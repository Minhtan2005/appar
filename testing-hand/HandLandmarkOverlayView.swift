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

                // 1. Vẽ xương nối từ cổ tay tới các gốc ngón tay
                if let wrist = landmarks.wrist {
                    drawBone(from: wrist, to: landmarks.thumbPoints.first, color: baseColor.opacity(0.85))
                    drawBone(from: wrist, to: landmarks.indexPoints.first, color: baseColor.opacity(0.85))
                    drawBone(from: wrist, to: landmarks.middlePoints.first, color: baseColor.opacity(0.85))
                    drawBone(from: wrist, to: landmarks.ringPoints.first, color: baseColor.opacity(0.85))
                    drawBone(from: wrist, to: landmarks.littlePoints.first, color: baseColor.opacity(0.85))
                }

                // 2. Vẽ các đốt ngón tay
                drawFingerChain(landmarks.thumbPoints, color: .orange)
                drawFingerChain(landmarks.indexPoints, color: baseColor)
                drawFingerChain(landmarks.middlePoints, color: .yellow)
                drawFingerChain(landmarks.ringPoints, color: .purple)
                drawFingerChain(landmarks.littlePoints, color: .pink)

                // 3. Vẽ các khớp tròn
                let intermediatePoints = landmarks.thumbPoints.dropLast()
                    + landmarks.indexPoints.dropLast()
                    + landmarks.middlePoints.dropLast()
                    + landmarks.ringPoints.dropLast()
                    + landmarks.littlePoints.dropLast()

                for pt in intermediatePoints {
                    let rect = CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7)
                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                    context.stroke(Path(ellipseIn: rect), with: .color(.black.opacity(0.5)), lineWidth: 1)
                }

                // 4. Các đầu ngón tay còn lại (Middle, Ring, Little)
                for tip in [landmarks.middlePoints.last, landmarks.ringPoints.last, landmarks.littlePoints.last].compactMap({ $0 }) {
                    let rect = CGRect(x: tip.x - 4.5, y: tip.y - 4.5, width: 9, height: 9)
                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                    context.stroke(Path(ellipseIn: rect), with: .color(.black.opacity(0.6)), lineWidth: 1.5)
                }

                // 5. CỔ TAY (Wrist - Màu riêng cho Calibration)
                if let wrist = landmarks.wrist {
                    let wSize: CGFloat = isDebugMode ? 14 : 10
                    let wristRect = CGRect(x: wrist.x - wSize/2, y: wrist.y - wSize/2, width: wSize, height: wSize)
                    context.fill(Path(ellipseIn: wristRect), with: .color(isDebugMode ? .purple : baseColor))
                    context.stroke(Path(ellipseIn: wristRect), with: .color(.white), lineWidth: 2)

                    if isDebugMode {
                        let tagText = Text("Cổ tay (\(Int(wrist.x)), \(Int(wrist.y)))")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.yellow)
                        context.draw(tagText, at: CGPoint(x: wrist.x, y: wrist.y + 14))
                    }
                }

                // 6. ĐẦU NGÓN TRỎ (IndexTip - Màu riêng cho Calibration)
                if let indexTip = landmarks.indexTip {
                    let iSize: CGFloat = isDebugMode ? 14 : 10
                    let indexRect = CGRect(x: indexTip.x - iSize/2, y: indexTip.y - iSize/2, width: iSize, height: iSize)
                    context.fill(Path(ellipseIn: indexRect), with: .color(.green))
                    context.stroke(Path(ellipseIn: indexRect), with: .color(.white), lineWidth: 2)

                    if isDebugMode {
                        let iText = Text("Trỏ")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.green)
                        context.draw(iText, at: CGPoint(x: indexTip.x, y: indexTip.y - 12))
                    }
                }

                // 7. ĐẦU NGÓN CÁI (ThumbTip - Màu riêng cho Calibration)
                if let thumbTip = landmarks.thumbTip {
                    let tSize: CGFloat = isDebugMode ? 14 : 10
                    let thumbRect = CGRect(x: thumbTip.x - tSize/2, y: thumbTip.y - tSize/2, width: tSize, height: tSize)
                    context.fill(Path(ellipseIn: thumbRect), with: .color(.orange))
                    context.stroke(Path(ellipseIn: thumbRect), with: .color(.white), lineWidth: 2)

                    if isDebugMode {
                        let tText = Text("Cái")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.orange)
                        context.draw(tText, at: CGPoint(x: thumbTip.x, y: thumbTip.y - 12))
                    }
                }

                // 8. ĐIỂM PINCH CENTER (Tâm chụm ngón phát sáng)
                if let pinch = hand.pinchCenter {
                    let glowRect = CGRect(x: pinch.x - 14, y: pinch.y - 14, width: 28, height: 28)
                    context.stroke(Path(ellipseIn: glowRect), with: .color(hand.gesture == .pinch ? .green : .cyan), lineWidth: 3)

                    let centerRect = CGRect(x: pinch.x - 5, y: pinch.y - 5, width: 10, height: 10)
                    context.fill(Path(ellipseIn: centerRect), with: .color(.white))
                    context.stroke(Path(ellipseIn: centerRect), with: .color(.black.opacity(0.5)), lineWidth: 1)

                    if isDebugMode, hand.gesture == .pinch {
                        let pText = Text("PINCH (\(Int(pinch.x)), \(Int(pinch.y)))")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(.green)
                        context.draw(pText, at: CGPoint(x: pinch.x, y: pinch.y + 16))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
