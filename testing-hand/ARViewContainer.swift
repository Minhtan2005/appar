//
//  ARViewContainer.swift
//  AR Hand Interaction
//

import SwiftUI
import ARKit
import SceneKit

struct ARViewContainer: UIViewRepresentable {
    @ObservedObject var manager: ARInteractionManager

    func makeUIView(context: Context) -> ARSCNView {
        let arView = ARSCNView(frame: .zero)
        arView.rendersContinuously = true
        manager.configureARView(arView)
        return arView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        if uiView.bounds.size.width > 0 && uiView.bounds.size.height > 0 {
            manager.updateViewportSize(uiView.bounds.size)
        }
        let targetTransform: CGAffineTransform = manager.isMirrorMode ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        if uiView.transform != targetTransform {
            uiView.transform = targetTransform
        }
    }
}
