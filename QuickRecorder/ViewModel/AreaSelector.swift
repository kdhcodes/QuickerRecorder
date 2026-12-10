//
//  AreaSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/20.
//

import SwiftUI
import ScreenCaptureKit
import Quartz

struct DashWindow: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .padding(2)
                        .foregroundColor(.blue.opacity(0.5))
                )
        }
    }
}

struct resizeView: View {
    private enum Field: Int, Hashable { case width, height }
    @FocusState private var focusedField: Field?
    
    @AppStorage("areaWidth")  private var areaWidth: Int = 600
    @AppStorage("areaHeight") private var areaHeight: Int = 450
    @AppStorage("highRes")    private var highRes: Int = 2
    
    var appDelegate = AppDelegate.shared
    var screen: SCDisplay!
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Text("Area Size:")
                TextField("", value: $areaWidth, formatter: NumberFormatter())
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .width)
                    .onChange(of: areaWidth) { newValue in
                        if !appDelegate.isResizing {
                            areaWidth = min(max(newValue, 1), screen.width)
                            resize()
                        }
                    }
                Image(systemName: "xmark").font(.system(size: 10, weight: .medium))
                TextField("", value: $areaHeight, formatter: NumberFormatter())
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .height)
                    .onChange(of: areaHeight) { newValue in
                        if !appDelegate.isResizing {
                            areaHeight = min(max(newValue, 1), screen.height)
                            resize()
                        }
                    }
            }
            HStack(spacing: 4) {
                Text("Output Size:")
                let scale = Int(screen.nsScreen!.backingScaleFactor)
                Text(" \(highRes == 2 ? areaWidth * scale : areaWidth) x \(highRes == 2 ? areaHeight * scale : areaHeight)")
            }
        }.onAppear{ focusedField = .width }
    }
    
    func resize() {
        closeAllWindow(except: "Start Recording".local)
        AppDelegate.shared.showAreaSelector(size: NSSize(width: areaWidth, height: areaHeight), noPanel: true)
    }
}

struct AreaSelector: View {
    @State private var isPopoverShowing = false
    @State private var resizePopoverShowing = false
    @State private var autoStop = 0
    @State private var nsWindow: NSWindow?
    
    var screen: SCDisplay!
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        ZStack {
            Color(nsColor: NSColor.windowBackgroundColor)
                .cornerRadius(10)
            VStack {
                HStack(spacing: 6) {
                    Spacer()
                    Button(action: {
                        nsWindow?.close()
                        for w in NSApp.windows.filter({$0.title == "Area Selector".local }) { w.close() }
                        appDelegate.stopGlobalMouseMonitor()
                        WindowHighlighter.shared.registerMouseMonitor(mode: 2)
                    }, label: {
                        VStack(spacing:0){
                            ZStack {
                                Image(systemName: "circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(.green)
                                Image("window.select")
                                    .resizable().scaledToFit()
                                    .foregroundStyle(.black)
                                    .frame(width: 27)
                                    .offset(y: 0.5)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                            .frame(width: 42, height: 41)
                            Text("Window Area")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                    }).buttonStyle(.plain)
                    Button(action: {
                        resizePopoverShowing = true
                    }, label: {
                        VStack{
                            Image(systemName: "viewfinder.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.blue)
                            Text("Resize")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                    })
                    .buttonStyle(.plain)
                    .sheet(isPresented: $resizePopoverShowing, content: {
                        HStack(spacing: 10) {
                            Button(action: {
                                resizePopoverShowing = false
                            }, label: {
                                VStack{
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                        .font(.system(size: 30))
                                        .foregroundStyle(.secondary)
                                    Text("Back")
                                        .foregroundStyle(.secondary)
                                        .font(.system(size: 12))
                                }
                                
                            }).buttonStyle(.plain)
                            resizeView(screen: screen)
                        }.padding()
                    })
                    Spacer()
                    OptionsView().padding(.horizontal, 10)
                    Spacer()
                    Button(action: {
                        isPopoverShowing = true
                    }, label: {
                        Image(systemName: "timer")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.blue)
                    })
                    .buttonStyle(.plain)
                    .padding(.top, 42.5)
                    .popover(isPresented: $isPopoverShowing, arrowEdge: .bottom, content: {
                        HStack {
                            Text(" Stop after".local)
                            TextField("", value: $autoStop, formatter: NumberFormatter())
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            Stepper("", value: $autoStop)
                                .padding(.leading, -10)
                            Text("minutes ".local)
                        }
                        .fixedSize()
                        .padding()
                    })
                    Button(action: {
                        startRecording()
                    }, label: {
                        VStack{
                            Image(systemName: "record.circle.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(.red)
                            Text("Start")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 12))
                        }
                    }).buttonStyle(.plain)
                    Spacer()
                }
            }.padding(.horizontal, 10)
            Button(action: {
                /*for w in NSApp.windows.filter({ $0.title == "Area Selector".local || $0.title == "Start Recording".local}) { w.close() }
                if let monitor = keyMonitor {
                    NSEvent.removeMonitor(monitor)
                    keyMonitor = nil
                }
                appDelegate.stopGlobalMouseMonitor()*/
                nsWindow?.close()
            }, label: {
                Image(systemName: "x.circle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
            })
            .buttonStyle(.plain)
            .padding(.top, -39)
            .padding(.leading, -389)
            .keyboardShortcut(.cancelAction)
        }
        .focusable(false)
        .frame(width: 790, height: 90)
        .background(WindowAccessor(onWindowOpen: { w in nsWindow = w }, onWindowClose: {
            DispatchQueue.main.async {
                // When the selector moves to another display, its replacement is already
                // open by the time this runs. Tearing down here would close the new
                // display's overlay (so no box can be drawn) and stop the monitors.
                if NSApp.windows.contains(where: { $0.title == "Start Recording".local && $0.isVisible }) { return }
                for w in NSApp.windows.filter({ $0.title == "Area Selector".local }) { w.close() }
                if let monitor = keyMonitor {
                    NSEvent.removeMonitor(monitor)
                    keyMonitor = nil
                }
                appDelegate.stopGlobalMouseMonitor()
            }
        }))
    }
    
    func startRecording() {
        // A zero-sized area crashes AVAssetWriter, so refuse it while the selector is still open.
        guard let area = SCContext.screenArea, area.width >= 1, area.height >= 1 else { NSSound.beep(); return }
        closeAllWindow()
        appDelegate.stopGlobalMouseMonitor()
        var window = NSWindow()
        guard let nsScreen = screen.nsScreen else { return }
        let frame = NSRect(x: Int(area.origin.x + nsScreen.frame.minX - 4),
                           y: Int(area.origin.y + nsScreen.frame.minY - 4),
                           width: Int(area.width + 8), height: Int(area.height + 8))
        window = NSWindow(contentRect: frame, styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
        window.hasShadow = false
        window.level = .screenSaver
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.title = "Area Overlayer".local
        window.backgroundColor = NSColor.clear
        window.contentView = NSHostingView(rootView: DashWindow())
        window.orderFront(self)
        appDelegate.createCountdownPanel(screen: screen) {
            SCContext.autoStop = autoStop
            appDelegate.prepRecord(type: "area", screens: screen, windows: nil, applications: nil)
        }
    }
}

class ScreenshotOverlayView: NSView {
    /// Boxes drawn on each display (by screen name) since the selector opened, so
    /// clicking over to another display and back restores the box drawn there.
    /// Cleared each time the selector opens, which then starts with no box.
    static var sessionAreas = [String: NSRect]()

    @AppStorage("areaWidth") private var areaWidth: Int = 600
    @AppStorage("areaHeight") private var areaHeight: Int = 450
    
    var selectionRect: NSRect? {
        didSet {
            updateMaskLayer()
            updateSelectionLayer()
        }
    }
    var initialLocation: NSPoint?
    var dragIng: Bool = false
    var activeHandle: ResizeHandle = .none
    var lastMouseLocation: NSPoint?
    /// Selection at mouse down, restored if the gesture leaves an unusably small one.
    var rectAtMouseDown: NSRect?
    /// Smallest area that can be recorded, in points.
    let minimumSelection: CGFloat = 10
    var size: NSSize
    var force: Bool

    let controlPointSize: CGFloat = 10.0
    let controlPointColor: NSColor = NSColor.systemYellow

    private var maskLayer: CAShapeLayer?
    private var selectionLayer: CAShapeLayer?
    private var controlPointLayers: [CAShapeLayer] = []

    init(frame: CGRect, size: NSSize, force: Bool) {
        self.size = size
        self.force = force
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Drawing should start on the very first click, even though the app usually isn't
    // active when the selector opens (hotkey, menu bar).
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Cursor rects only apply in the active app's key window; a tracking area that is
    // always active keeps the crosshair however the selector was opened.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved, .cursorUpdate], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseEntered(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if force {
            // Opened from the Resize sheet with an explicit size: centre a box of that size.
            selectionRect = NSRect(x: (self.frame.width - size.width) / 2, y: (self.frame.height - size.height) / 2, width: size.width, height: size.height)
        } else if let name = self.window?.screen?.localizedName, let area = Self.sessionAreas[name], bounds.contains(area) {
            selectionRect = area
        } else {
            // No preset box: the screen dims and you drag to draw one straight away.
            selectionRect = nil
        }
        if self.window != nil {
            if let rect = selectionRect {
                areaWidth = Int(rect.width)
                areaHeight = Int(rect.height)
            }
            SCContext.screenArea = selectionRect
        }
        updateMaskLayer()
        updateSelectionLayer()
        setupControlPoints()
    }

     private func updateMaskLayer() {
        maskLayer?.removeFromSuperlayer()

         let path = CGMutablePath()
         path.addRect(bounds)
         if let rect = selectionRect { path.addRect(rect) }

         let mask = CAShapeLayer()
         mask.path = path
         mask.fillRule = .evenOdd
         mask.fillColor = NSColor.black.withAlphaComponent(0.5).cgColor
         self.layer?.addSublayer(mask)
         maskLayer = mask
     }


    private func updateSelectionLayer() {
        selectionLayer?.removeFromSuperlayer()
        controlPointLayers.forEach{
           $0.removeFromSuperlayer()
        }
        controlPointLayers.removeAll()
        
        guard let rect = selectionRect else { return }
    
        let path = CGPath(rect: rect, transform: nil)
    
        let shapeLayer = CAShapeLayer()
        shapeLayer.path = path
        shapeLayer.fillColor = NSColor.init(white: 1, alpha: 0.01).cgColor
        shapeLayer.strokeColor = NSColor.white.cgColor
        shapeLayer.lineWidth = 4.0
        shapeLayer.lineDashPattern = [4,4]
    
        self.layer?.addSublayer(shapeLayer)
        self.selectionLayer = shapeLayer
    
        setupControlPoints()
    }
    
    private func setupControlPoints() {
      guard let rect = selectionRect else { return }
        
      for handle in ResizeHandle.allCases {
        if let point = controlPointForHandle(handle, inRect: rect) {
             let controlPointRect = NSRect(origin: point, size: CGSize(width: controlPointSize, height: controlPointSize))
              let controlPointPath = CGPath(ellipseIn: controlPointRect, transform: nil)
              
              let controlLayer = CAShapeLayer()
              controlLayer.path = controlPointPath
              controlLayer.fillColor = controlPointColor.cgColor
            
             layer?.addSublayer(controlLayer)
             controlPointLayers.append(controlLayer)
        }
      }
    }

    func handleForPoint(_ point: NSPoint) -> ResizeHandle {
        guard let rect = selectionRect else { return .none }

        for handle in ResizeHandle.allCases {
            if let controlPoint = controlPointForHandle(handle, inRect: rect), NSRect(origin: controlPoint, size: CGSize(width: controlPointSize, height: controlPointSize)).contains(point) {
                return handle
            }
        }
        return .none
    }

    func controlPointForHandle(_ handle: ResizeHandle, inRect rect: NSRect) -> NSPoint? {
        switch handle {
        case .topLeft:
            return NSPoint(x: rect.minX - controlPointSize / 2 - 1, y: rect.maxY - controlPointSize / 2 + 1)
        case .top:
            return NSPoint(x: rect.midX - controlPointSize / 2, y: rect.maxY - controlPointSize / 2 + 1)
        case .topRight:
            return NSPoint(x: rect.maxX - controlPointSize / 2 + 1, y: rect.maxY - controlPointSize / 2 + 1)
        case .right:
            return NSPoint(x: rect.maxX - controlPointSize / 2 + 1, y: rect.midY - controlPointSize / 2)
        case .bottomRight:
            return NSPoint(x: rect.maxX - controlPointSize / 2 + 1, y: rect.minY - controlPointSize / 2 - 1)
        case .bottom:
            return NSPoint(x: rect.midX - controlPointSize / 2, y: rect.minY - controlPointSize / 2 - 1)
        case .bottomLeft:
            return NSPoint(x: rect.minX - controlPointSize / 2 - 1, y: rect.minY - controlPointSize / 2 - 1)
        case .left:
            return NSPoint(x: rect.minX - controlPointSize / 2 - 1, y: rect.midY - controlPointSize / 2)
        case .none:
            return nil
        }
    }

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        initialLocation = location
        lastMouseLocation = location
        rectAtMouseDown = selectionRect
        activeHandle = handleForPoint(location)
        if let rect = selectionRect, NSPointInRect(location, rect) { dragIng = true }
        AppDelegate.shared.isResizing = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard var initialLocation = initialLocation else { return }
        let currentLocation = convert(event.locationInWindow, from: nil)
        if activeHandle != .none {

            // Calculate new rectangle size and position
            var newRect = selectionRect ?? CGRect.zero

            // Get last mouse location
            let lastLocation = lastMouseLocation ?? currentLocation

            let deltaX = currentLocation.x - lastLocation.x
            let deltaY = currentLocation.y - lastLocation.y

            switch activeHandle {
            case .topLeft:
                newRect.origin.x = min(newRect.origin.x + newRect.size.width - 20, newRect.origin.x + deltaX)
                newRect.size.width = max(20, newRect.size.width - deltaX)
                newRect.size.height = max(20, newRect.size.height + deltaY)
            case .top:
                newRect.size.height = max(20, newRect.size.height + deltaY)
            case .topRight:
                newRect.size.width = max(20, newRect.size.width + deltaX)
                newRect.size.height = max(20, newRect.size.height + deltaY)
            case .right:
                newRect.size.width = max(20, newRect.size.width + deltaX)
            case .bottomRight:
                newRect.origin.y = min(newRect.origin.y + newRect.size.height - 20, newRect.origin.y + deltaY)
                newRect.size.width = max(20, newRect.size.width + deltaX)
                newRect.size.height = max(20, newRect.size.height - deltaY)
            case .bottom:
                newRect.origin.y = min(newRect.origin.y + newRect.size.height - 20, newRect.origin.y + deltaY)
                newRect.size.height = max(20, newRect.size.height - deltaY)
            case .bottomLeft:
                newRect.origin.y = min(newRect.origin.y + newRect.size.height - 20, newRect.origin.y + deltaY)
                newRect.origin.x = min(newRect.origin.x + newRect.size.width - 20, newRect.origin.x + deltaX)
                newRect.size.width = max(20, newRect.size.width - deltaX)
                newRect.size.height = max(20, newRect.size.height - deltaY)
            case .left:
                newRect.origin.x = min(newRect.origin.x + newRect.size.width - 20, newRect.origin.x + deltaX)
                newRect.size.width = max(20, newRect.size.width - deltaX)
            default:
                break
            }
            self.selectionRect = newRect
            initialLocation = currentLocation // Update initial location for continuous dragging
            lastMouseLocation = currentLocation // Update last mouse location
            areaWidth = Int(selectionRect!.width)
            areaHeight = Int(selectionRect!.height)
        } else {
            if dragIng {
                dragIng = true
                // 计算移动偏移量
                let deltaX = currentLocation.x - initialLocation.x
                let deltaY = currentLocation.y - initialLocation.y

                // 更新矩形位置
                let x = self.selectionRect?.origin.x
                let y = self.selectionRect?.origin.y
                let w = self.selectionRect?.size.width
                let h = self.selectionRect?.size.height
                self.selectionRect?.origin.x = min(max(0.0, x! + deltaX), self.frame.width - w!)
                self.selectionRect?.origin.y = min(max(0.0, y! + deltaY), self.frame.height - h!)
                initialLocation = currentLocation
            } else {
                //dragIng = false
                // 创建新矩形
                let maxFrame = bounds
                let origin = NSPoint(x: max(maxFrame.origin.x, min(initialLocation.x, currentLocation.x)), y: max(maxFrame.origin.y, min(initialLocation.y, currentLocation.y)))
                var maxH = abs(currentLocation.y - initialLocation.y)
                var maxW = abs(currentLocation.x - initialLocation.x)
                if currentLocation.y < maxFrame.origin.y { maxH = initialLocation.y }
                if currentLocation.x < maxFrame.origin.x { maxW = initialLocation.x }
                let size = NSSize(width: maxW, height: maxH)
                self.selectionRect = NSIntersectionRect(maxFrame, NSRect(origin: origin, size: size))
                areaWidth = Int(selectionRect!.width)
                areaHeight = Int(selectionRect!.height)
                //initialLocation = currentLocation
            }
            self.initialLocation = initialLocation
        }
        lastMouseLocation = currentLocation
    }

    override func mouseUp(with event: NSEvent) {
        initialLocation = nil
        activeHandle = .none
        dragIng = false
        AppDelegate.shared.isResizing = false
        // A click outside the box (or a tiny drag) starts a new, near-empty selection.
        // Keep the previous one instead; a zero-width area crashes the recorder.
        if let rect = selectionRect, rect.width < minimumSelection || rect.height < minimumSelection {
            selectionRect = rectAtMouseDown // nil if there was no box yet
            if let previous = rectAtMouseDown {
                areaWidth = Int(previous.width)
                areaHeight = Int(previous.height)
            }
        }
        rectAtMouseDown = nil
        if let rect = selectionRect {
            SCContext.screenArea = rect
            // Remember it for this display, so switching away and back restores it.
            if let name = window?.screen?.localizedName { Self.sessionAreas[name] = rect }
        }
    }
}

class ScreenshotWindow: NSPanel {
    
    init(contentRect: NSRect, backing bufferingType: NSWindow.BackingStoreType, defer flag: Bool, size: NSSize, force: Bool = false) {
        let overlayView = ScreenshotOverlayView(frame: contentRect, size:size, force: force)
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: bufferingType, defer: flag)
        self.isOpaque = false
        self.hasShadow = false
        self.level = .statusBar
        self.backgroundColor = NSColor.clear
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.isReleasedWhenClosed = false
        self.contentView = overlayView
        
        if keyMonitor != nil { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: NSEvent.EventTypeMask.keyDown, handler: myKeyDownEvent)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Borderless panels can't become key by default, so Esc never reached the app. As a
    // non-activating panel it takes the keyboard without activating the app.
    override var canBecomeKey: Bool { true }

    func myKeyDownEvent(event: NSEvent) -> NSEvent? {
        if event.keyCode == 53 && !event.isARepeat {
            // The monitor is shared across display switches, so `self` may be an overlay
            // that's already closed: close the current selector windows by title.
            for w in NSApp.windows where w.title == "Area Selector".local || w.title == "Start Recording".local { w.close() }
            AppDelegate.shared.stopGlobalMouseMonitor()
            if let monitor = keyMonitor {
                NSEvent.removeMonitor(monitor)
                keyMonitor = nil
            }
            // Opened in place of the launcher, or from it: go back to it to choose another mode.
            if escapeAreaSelectorToLauncher {
                escapeAreaSelectorToLauncher = false
                showLauncherNextOpen = true
                _ = AppDelegate.shared.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            }
            return nil
        }
        return event
    }
}

enum ResizeHandle: CaseIterable {
    case none
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    
    static var allCases: [ResizeHandle] {
        return [.none, .topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]
    }
}
