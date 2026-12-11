//
//  CameraOverlayer.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/29.
//

import SwiftUI
import AppKit
import Foundation
import AVFoundation

extension AppDelegate {
    /// The camera overlay (docs/design-handoff, screen 04): a 180pt circle with a white
    /// border and a soft shadow, starting at the bottom left. Drag it to move it.
    func startCameraOverlayer(size: NSSize = NSSize(width: 212, height: 212)) {
        guard let screen = SCContext.getScreenWithMouse() else { return }
        camWindow.contentView = NSHostingView(rootView: SwiftCameraView(type: .camera))
        var frame = NSRect(x: screen.visibleFrame.minX + 24, y: screen.visibleFrame.minY + 24,
                           width: size.width, height: size.height)
        // Wherever it was last dragged to, if that's still on a screen.
        if let saved = ud.string(forKey: "cameraOverlayFrame").map(NSRectFromString),
           NSScreen.screens.contains(where: { $0.frame.intersects(saved) }) {
            frame = saved
        }
        camWindow.setFrame(frame, display: true)
        camWindow.isOpaque = false
        camWindow.hasShadow = false
        camWindow.aspectRatio = NSSize(width: 1, height: 1)
        camWindow.orderFront(self)
    }
}

struct CameraView: NSViewRepresentable {
    var type: StreamType!
    func makeNSView(context: Context) -> CameraNSView {
        let cameraView = CameraNSView(frame: .zero, type: type)
        return cameraView
    }

    func updateNSView(_ nsView: CameraNSView, context: Context) {
        // Update the view
    }
}

class CameraNSView: NSView {
    let type: StreamType
    var session: AVCaptureSession?
    var previewLayer: AVCaptureVideoPreviewLayer? = nil
    
    init(frame frameRect: NSRect, type: StreamType) {
        self.type = type
        super.init(frame: frameRect)
        wantsLayer = true
        setupCaptureSession()
    }
        
    required init?(coder decoder: NSCoder) {
        // 如果您的类型不是一个可选类型，您可以将其设置为一个默认值
        self.type = .camera
        super.init(coder: decoder)
        wantsLayer = true
        setupCaptureSession()
    }
    
    private func setupCaptureSession() {
        session = type == .idevice ? SCContext.previewSession : SCContext.cameraSession
        guard let session = session else { return }
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer!.frame = bounds
        if type == .idevice {
            previewLayer!.videoGravity = AVLayerVideoGravity.resizeAspect
        }
        if type == .camera {
            previewLayer!.videoGravity = AVLayerVideoGravity.resizeAspectFill
            previewLayer!.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        }
        layer?.addSublayer(previewLayer!)
    }
    
    override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }

    // The overlay window can't be dragged by its background (the click lands in this
    // view inside a SwiftUI hosting view), so the view starts the window drag itself.
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

struct SwiftCameraView: View {
    var type: StreamType!
    @State private var hover = false
    
    var body: some View {
        Group {
            if type == .camera {
                // A circle with a white border and a soft shadow; the window is square
                // and the padding leaves room for the shadow.
                content
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
                    .padding(16)
            } else {
                content
            }
        }
        .onHover { hovering in
            hideMousePointer = hovering
            hideScreenMagnifier = hovering
        }
    }

    private var content: some View {
        GeometryReader { geometry in
            ZStack {
                if type == .idevice {
                    Color.black
                    Text("Please unlock!")
                        .foregroundStyle(.white)
                }
                ZStack(alignment: .bottomTrailing) {
                    CameraView(type: type)
                    // The iPhone/iPad preview can be hidden; the recording comes from the
                    // device, so it carries on, and the menu bar's "Show Device Preview"
                    // brings the preview back. The camera bubble has no controls: they'd be
                    // recorded along with it.
                    if type == .idevice {
                        Button {
                            NSApp.closeWindows(.deviceOverlay)
                        } label: {
                            ZStack {
                                Circle().frame(width: 30)
                                    .foregroundStyle(hover ? .blue : .gray)
                                Image(systemName: "eye.slash")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .opacity(hover ? 0.8 : 0.2)
                            .onHover { hovering in hover = hovering }
                        }
                        .buttonStyle(.plain)
                        .padding(10)
                        .help(String(localized: "Hide preview (still recording)"))
                        .accessibilityLabel(String(localized: "Hide preview"))
                    }
                }.frame(width: geometry.size.width, height: geometry.size.height)
                if SCContext.streamType == .window {
                    Text(String(localized: "Unable to use camera overlayer when recording a single window!"))
                    .padding()
                    .colorInvert()
                    .background(.secondary)
                }
            }
        }
        .frame(minWidth: 100, minHeight: 100)
    }
}
