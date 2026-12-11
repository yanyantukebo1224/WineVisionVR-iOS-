import SwiftUI
import MetalKit

struct IOSVRHostView: UIViewRepresentable {
    let controller: IOSVRHostController

    func makeUIView(context: Context) -> UIView {
        controller.start()
        if let view = controller.metalView { return view }
        let fallback = UIView()
        fallback.backgroundColor = .black
        return fallback
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
