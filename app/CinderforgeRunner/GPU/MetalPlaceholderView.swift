import MetalKit
import SwiftUI

/// Minimal Metal view for the overnight PoC. Not a game renderer.
struct MetalPlaceholderView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.clearColor = MTLClearColor(red: 0.12, green: 0.05, blue: 0.03, alpha: 1)
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.delegate = context.coordinator
        context.coordinator.device = view.device
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Coordinator: NSObject, MTKViewDelegate {
        var device: MTLDevice?
        private var commandQueue: MTLCommandQueue?
        private var hue: Double = 0.55

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            hue += 0.002
            if hue > 0.75 {
                hue = 0.45
            }
            view.clearColor = MTLClearColor(
                red: 0.10 + hue * 0.15,
                green: 0.04 + hue * 0.04,
                blue: 0.02,
                alpha: 1
            )
            guard let device = view.device ?? device else {
                return
            }
            if commandQueue == nil {
                commandQueue = device.makeCommandQueue()
            }
            guard let drawable = view.currentDrawable,
                  let descriptor = view.currentRenderPassDescriptor,
                  let queue = commandQueue,
                  let buffer = queue.makeCommandBuffer(),
                  let encoder = buffer.makeRenderCommandEncoder(descriptor: descriptor)
            else {
                return
            }
            encoder.endEncoding()
            buffer.present(drawable)
            buffer.commit()
        }
    }
}

