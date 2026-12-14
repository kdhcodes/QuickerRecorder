//
//  QuickRecorderApp.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//

import AppKit
import SwiftUI
import AVFAudio
import AVFoundation
import ScreenCaptureKit
import UserNotifications
import KeyboardShortcuts
import ServiceManagement
import CoreMediaIO

var scPerm = false
let fd = FileManager.default
/// Default output folder. Recordings are usually pasted somewhere and not kept, so they
/// go to the per-user temp folder, which macOS clears out by itself.
let tempSaveDirectory = fd.temporaryDirectory.appendingPathComponent("QuickerRecorder").path
let ud = UserDefaults.standard
var statusBarItem: NSStatusItem!
var mouseMonitor: Any?
var localMouseMonitor: Any?
var keyMonitor: Any?
var magnifierCaptureInFlight = false
var hideMousePointer = false
var hideScreenMagnifier = false
let updateTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
let mousePointer = NSWindow(contentRect: NSRect(x: -70, y: -70, width: 70, height: 70), styleMask: [.borderless], backing: .buffered, defer: false)
let screenMagnifier = NSWindow(contentRect: NSRect(x: -402, y: -402, width: 402, height: 348), styleMask: [.borderless], backing: .buffered, defer: false)
let camWindow = NSPanel(contentRect: NSRect(x: 200, y: 200, width: 200, height: 200), styleMask: [.fullSizeContentView, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
let deviceWindow = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 200, height: 200), styleMask: [.fullSizeContentView, .resizable], backing: .buffered, defer: false)
let controlPanel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.fullSizeContentView], backing: .buffered, defer: false)
let countdownPanel = NNSWindow(contentRect: NSRect(x: 0, y: 0, width: 120, height: 120), styleMask: [.fullSizeContentView], backing: .buffered, defer: false)

@main
struct QuickerRecorderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    init() {
        // Dock icon and ⌘-Tab while a window is open, even with "Keep in Dock" off.
        DockPolicy.shared.start()
    }

    var body: some Scene {
        DocumentGroup(newDocument: qmaPackageHandle()) { file in
            //if SCContext.stream == nil {
                if let fileURL = file.fileURL {
                    qmaPlayerView(document: file.$document, fileURL: fileURL)
                        .frame(minWidth: 400, minHeight: 100, maxHeight: 100)
                        .focusable(false)
                }
            //}
        }
        .myWindowIsContentResizable()
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .saveItem) {}
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .textEditing) {}
        }
        
        Settings {
            SettingsView()
        }
        .handlesExternalEvents(matching: [])
        .commands {
            CommandGroup(replacing: .newItem) {}
            // The About panel holds the licence notices (see showAboutPanel).
            CommandGroup(replacing: .appInfo) {
                Button(String(format: String(localized: "About %@"), Bundle.main.appName), action: showAboutPanel)
            }
        }
    }
}

extension Scene {
    func myWindowIsContentResizable() -> some Scene {
        return self.windowResizability(.contentSize)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, SCStreamDelegate, SCStreamOutput, AVCaptureVideoDataOutputSampleBufferDelegate  {
    static let shared = AppDelegate()
    var filter: SCContentFilter?
    var isCameraReady = false
    var isPresenterON = false
    var presenterType = "OFF"
    var frameQueue = FixedLengthArray<CMTime>(maxLength: 20)
    
    @AppStorage("showOnDock")       var showOnDock: Bool = true
    @AppStorage("showMenubar")      var showMenubar: Bool = false
    @AppStorage("enableAEC")        var enableAEC: Bool = false
    @AppStorage("recordMic")        var recordMic: Bool = false
    @AppStorage("micDevice")        var micDevice: String = "default"
    @AppStorage("remuxAudio")       var remuxAudio: Bool = true
    @AppStorage("recordWinSound")   var recordWinSound: Bool = true
    @AppStorage("recordHDR")        var recordHDR: Bool = false
    @AppStorage("encoder")          var encoder: Encoder = .h265
    @AppStorage("highRes")          var highRes: Int = 2
    @AppStorage("AECLevel")         var AECLevel: String = "mid"
    @AppStorage("withAlpha")        var withAlpha: Bool = false
    @AppStorage("saveDirectory")    var saveDirectory: String?
    @AppStorage("countdown")        var countdown: Int = 0
    @AppStorage("poSafeDelay")      var poSafeDelay: Int = 1
    @AppStorage("highlightMouse")   var highlightMouse: Bool = false
    @AppStorage("includeMenuBar")   var includeMenuBar: Bool = true
    @AppStorage("hideDesktopFiles") var hideDesktopFiles: Bool = false
    @AppStorage("trimAfterRecord")  var trimAfterRecord: Bool = false
    @AppStorage("hideSelf")         var hideSelf: Bool = true
    @AppStorage("preventSleep")     var preventSleep: Bool = true
    @AppStorage("background")       var background: BackgroundType = .wallpaper
    @AppStorage("showMouse")        var showMouse: Bool = true
    @AppStorage("frameRate")        var frameRate: Int = 60
    @AppStorage("videoQuality")     var videoQuality: Double = 1.0
    @AppStorage("videoFormat")      var videoFormat: VideoFormat = .mp4
    @AppStorage("audioFormat")      var audioFormat: AudioFormat = .aac
    @AppStorage("audioQuality")     var audioQuality: AudioQuality = .high
    @AppStorage("pixelFormat")      var pixelFormat: PixFormat = .delault
    @AppStorage("hideCCenter")      var hideCCenter: Bool = false
    
    func mousePointerReLocation(event: NSEvent) {
        if event.type == .scrollWheel { return }
        if !highlightMouse || hideMousePointer || SCContext.stream == nil || SCContext.streamType == .window {
            mousePointer.orderOut(nil)
            return
        }
        // Screen coordinates: events over the app's own windows (the recording controls,
        // the menu) come with window coordinates, which threw the circle off.
        let mouseLocation = NSEvent.mouseLocation
        var windowFrame = mousePointer.frame
        windowFrame.origin = NSPoint(x: mouseLocation.x - windowFrame.width / 2, y: mouseLocation.y - windowFrame.height / 2)
        mousePointer.contentView = NSHostingView(rootView: MousePointerView(event: event))
        mousePointer.setFrameOrigin(windowFrame.origin)
        mousePointer.orderFront(nil)
    }
    
    func screenMagnifierReLocation(event: NSEvent) {
        if !SCContext.isMagnifierEnabled || hideScreenMagnifier { screenMagnifier.orderOut(nil); return }
        let mouseLocation = NSEvent.mouseLocation
        var windowFrame = screenMagnifier.frame
        windowFrame.origin = NSPoint(x: mouseLocation.x - windowFrame.width / 2, y: mouseLocation.y - windowFrame.height / 2)
        screenMagnifier.setFrameOrigin(windowFrame.origin)
        // One capture at a time; mouse events arrive far faster than captures finish.
        guard !magnifierCaptureInFlight else { return }
        magnifierCaptureInFlight = true
        let region = NSRect(x: mouseLocation.x - 67, y: mouseLocation.y - 58, width: 134, height: 116)
        Task {
            let image = await NSImage.captureScreenRegion(region)
            await MainActor.run {
                magnifierCaptureInFlight = false
                guard let image, SCContext.isMagnifierEnabled, !hideScreenMagnifier else { return }
                screenMagnifier.contentView = NSHostingView(rootView: ScreenMagnifier(screenShot: image, event: event))
                screenMagnifier.orderFront(nil)
            }
        }
    }
    
    /// Moves the cursor highlight and magnifier with the pointer. Global events cover
    /// other apps; local ones cover this app's windows (recording controls, camera).
    func registerGlobalMouseMonitor() {
        stopGlobalMouseMonitor()
        let events: NSEvent.EventTypeMask = [.mouseMoved, .rightMouseUp, .rightMouseDown, .rightMouseDragged, .leftMouseUp, .leftMouseDown, .leftMouseDragged, .otherMouseUp, .otherMouseDown, .otherMouseDragged]
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { event in
            self.mousePointerReLocation(event: event)
            self.screenMagnifierReLocation(event: event)
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { event in
            self.mousePointerReLocation(event: event)
            self.screenMagnifierReLocation(event: event)
            return event
        }
    }
        
    func stopGlobalMouseMonitor() {
        mousePointer.orderOut(nil)
        if let monitor = mouseMonitor { NSEvent.removeMonitor(monitor); mouseMonitor = nil }
        if let monitor = localMouseMonitor { NSEvent.removeMonitor(monitor); localMouseMonitor = nil }
    }
    
    func applicationWillTerminate(_ aNotification: Notification) {
        RecordingStatusItem.shared.stop()
    }
    
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            showTrimWindow(url: url)
        }
    }
    
    /// True when macOS opened the app at login. Read from the launch Apple event, which
    /// is only current during applicationWillFinishLaunching: the old login items mark
    /// it, and "Launch at login" (SMAppService) launches with no event at all, where an
    /// open from Finder, the Dock or Spotlight always sends one.
    private var launchedAtLogin = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let markedAsLoginItem = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        // No event alone isn't enough: Xcode and Terminal launch without one too, but
        // only launchd (process 1) starts a login item.
        launchedAtLogin = markedAsLoginItem
            || (event == nil && getppid() == 1 && SMAppService.mainApp.status == .enabled)
        scPerm = SCContext.updateAvailableContentSync() != nil
        
        let process = NSWorkspace.shared.runningApplications.filter({ $0.bundleIdentifier == Bundle.main.bundleIdentifier })
        if process.count > 1 {
            DispatchQueue.main.async {
                let button = createAlert(title: "QuickerRecorder is Running", message: "Please do not run multiple instances!", button1: "Quit").runModal()
                if button == .alertFirstButtonReturn { NSApp.terminate(self) }
            }
        }
        
        ud.register( // default defaults (used if not set)
            defaults: [
                "audioFormat": AudioFormat.aac.rawValue,
                "audioQuality": AudioQuality.high.rawValue,
                "background": BackgroundType.wallpaper.rawValue,
                "frameRate": 60,
                "highRes": 2,
                "hideSelf": true,
                "highlightMouse" : false,
                "hideDesktopFiles": false,
                "includeMenuBar": true,
                "videoQuality": 1.0,
                "countdown": 0,
                "videoFormat": VideoFormat.mp4.rawValue,
                "pixelFormat": PixFormat.delault.rawValue,
                "encoder": Encoder.h264.rawValue,
                "poSafeDelay": 1,
                "saveDirectory": tempSaveDirectory as NSString,
                "showMouse": true,
                "recordMic": false,
                "remuxAudio": true,
                "recordWinSound": true,
                "trimAfterRecord": true,
                "showOnDock": true,
                "showMenubar": false,
                "enableAEC": false,
                "recordHDR": false,
                "preventSleep": true,
                "copyToClipboard": true,
                "showRecordingHUD": false,
            ]
        )
        
        if highRes == 0 { highRes = 2 }
        if showOnDock { NSApp.setActivationPolicy(.regular) }
        
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error { print("Notification authorization denied: \(error.localizedDescription)") }
        }
        
        var allow : UInt32 = 1
        let dataSize : UInt32 = 4
        let zero : UInt32 = 0
        var prop = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &prop, zero, nil, dataSize, &allow)

        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusBarItem.button?.image = NSImage()

        mousePointer.title = String(localized: "Mouse Pointer")
        mousePointer.level = .screenSaver
        mousePointer.ignoresMouseEvents = true
        mousePointer.isReleasedWhenClosed = false
        mousePointer.backgroundColor = NSColor.clear
        
        screenMagnifier.title = String(localized: "Screen Magnifier")
        screenMagnifier.level = .floating
        screenMagnifier.ignoresMouseEvents = true
        screenMagnifier.isReleasedWhenClosed = false
        screenMagnifier.backgroundColor = NSColor.clear
        
        camWindow.title = String(localized: "Camera Overlayer")
        camWindow.identifier = .cameraOverlay
        // Above the area selector's overlay (.statusBar), so the camera can be dragged
        // into place while choosing the area.
        camWindow.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        camWindow.isReleasedWhenClosed = false
        camWindow.isMovableByWindowBackground = true
        camWindow.backgroundColor = NSColor.clear
        camWindow.collectionBehavior = [.canJoinAllSpaces]
        
        countdownPanel.title = String(localized: "Countdown Panel")
        countdownPanel.identifier = .countdown
        countdownPanel.level = .floating
        countdownPanel.isReleasedWhenClosed = false
        countdownPanel.isMovableByWindowBackground = false
        countdownPanel.backgroundColor = NSColor.clear
        
        deviceWindow.title = String(localized: "iDevice Overlayer")
        deviceWindow.identifier = .deviceOverlay
        deviceWindow.level = .floating
        deviceWindow.isReleasedWhenClosed = false
        deviceWindow.isMovableByWindowBackground = true
        deviceWindow.backgroundColor = NSColor.clear
        
        controlPanel.title = String(localized: "Recording Controller")
        controlPanel.isOpaque = false
        controlPanel.hasShadow = false
        controlPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        controlPanel.level = .floating
        controlPanel.titleVisibility = .hidden
        controlPanel.backgroundColor = NSColor.clear
        controlPanel.isReleasedWhenClosed = false
        controlPanel.titlebarAppearsTransparent = true
        controlPanel.isMovableByWindowBackground = true
        
        
        KeyboardShortcuts.onKeyDown(for: .saveFrame) { if SCContext.stream != nil { SCContext.saveFrame = true }}
        KeyboardShortcuts.onKeyDown(for: .screenMagnifier) { if SCContext.stream != nil { SCContext.isMagnifierEnabled.toggle() }}
        KeyboardShortcuts.onKeyDown(for: .stop) { RecordingStatusItem.shared.stop() }
        KeyboardShortcuts.onKeyDown(for: .pauseResume) { if SCContext.stream != nil { SCContext.pauseRecording() }}
        // The start hotkeys refresh the shareable content first, so windows and apps
        // opened since the last refresh are found (and excluded apps really excluded).
        KeyboardShortcuts.onKeyDown(for: .startWithAudio) { [self] in
            if SCContext.streamType != nil { return }
            closeAllWindow()
            withFreshContent { self.beginRecording(.audio, countdown: false, useStopAfter: false) }
        }
        KeyboardShortcuts.onKeyDown(for: .startWithScreen) { [self] in
            if SCContext.streamType != nil { return }
            closeAllWindow()
            withFreshContent {
                guard let display = SCContext.getSCDisplayWithMouse() else { return }
                self.beginRecording(.display(display), countdown: false, useStopAfter: false)
            }
        }
        KeyboardShortcuts.onKeyDown(for: .startWithArea) { [self] in
            if SCContext.streamType != nil { return }
            closeAllWindow()
            self.showAreaSelectorFollowingMouse()
        }
        KeyboardShortcuts.onKeyDown(for: .startWithWindow) { [self] in
            if SCContext.streamType != nil { return }
            closeAllWindow()
            let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
            withFreshContent {
                guard let pid, let scWindow = SCContext.getWindows().first(where: { $0.owningApplication?.processID == pid && $0.title != "" && $0.isOnScreen }) else { return }
                guard let display = SCContext.getSCDisplayWithMouse() else { return }
                self.beginRecording(.windows([scWindow], on: display), countdown: false, useStopAfter: false)
            }
        }
        updateStatusBar()
    }
    
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        Updates.shared.start()
        closeAllWindow()
        installCameraPreviewObservers()
        // Starting the app just starts it: the menu bar item and the shortcuts are
        // ready, and opening it again (Dock, Spotlight, Finder) shows area selection.
        // The exception is a launch by hand with neither a Dock icon nor a menu bar
        // item, which would otherwise show no sign of the app at all.
        if !showOnDock && !showMenubar && !launchedAtLogin {
            _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
        }
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if SCContext.stream == nil {
            let w1 = NSApp.windows.filter({ !$0.title.contains("Item-0") && !$0.title.isEmpty && $0.isVisible })
            let w2 = w1.filter({ !$0.title.contains(".qma") })
            if (!w1.isEmpty && w2.isEmpty) || w1.isEmpty {
                // Area selection is the app's home; its toolbar starts the other modes.
                showAreaSelectorFollowingMouse()
            }
        }
        return false
    }
    
    /// - Parameter fromAreaSelection: closing Settings then goes back to area selection.
    func openSettingPanel(fromAreaSelection: Bool = false) {
        if fromAreaSelection { BackToAreaSelection.arm(.settings) } else { BackToAreaSelection.disarm(.settings) }
        NSApp.activate(ignoringOtherApps: true)
        // Settings remembers where it was; bring it to the display you're working on
        // before it shows. The first time it's created, SettingsWindowHook does this.
        if let settings = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("Settings") == true }) {
            moveToPointerScreen(settings)
        }
        // The app menu's "Settings…" item (⌘,), found by its shortcut rather than its
        // position, which changes as items are added or removed.
        if let settings = NSApp.mainMenu?.items.first?.submenu?.items.first(where: {
            $0.keyEquivalent == "," && $0.keyEquivalentModifierMask == .command
        }) {
            settings.performAction()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }

    /// Centres a window on the display under the pointer, unless it's already there.
    func moveToPointerScreen(_ window: NSWindow) {
        guard let screen = SCContext.getScreenWithMouse(), window.screen != screen else { return }
        let frame = screen.visibleFrame
        window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2,
                                      y: frame.midY - window.frame.height / 2))
    }
    
    class EscPanel: NSPanel {
        override func cancelOperation(_ sender: Any?) {
            self.close()
        }
        override var canBecomeKey: Bool {
            return true
        }
    }
}

/// Closes the app's windows, except the menu bar item, audio packages being played,
/// the camera overlay and windows with the role `except`.
func closeAllWindow(except: NSUserInterfaceItemIdentifier? = nil) {
    // The area selector's key and click monitors live outside its windows; closing the
    // windows alone would leave them running (and a click could reopen the overlay).
    if except != .areaSelector, NSApp.windows(.areaSelector).contains(where: \.isVisible) {
        AppDelegate.shared.closeAreaSelector()
    }
    if WindowHighlighter.shared.isPicking { WindowHighlighter.shared.stopMouseMonitor() }
    DisplayPicker.shared.stop()
    // The camera overlay is left alone: it's previewed before recording and carries on
    // into it (see AppDelegate.updateCameraPreview); recording's stop closes it.
    for w in NSApp.windows.filter({
        $0.title != "Item-0" && $0.title != ""
        && !$0.title.lowercased().contains(".qma")
        && $0.identifier != .cameraOverlay
        && (except == nil || $0.identifier != except) }) { w.close() }
}

func process(path: String, arguments: [String]) -> String? {
    let task = Process()
    task.launchPath = path
    task.arguments = arguments
    task.standardError = Pipe()
    
    let outputPipe = Pipe()
    defer {
        outputPipe.fileHandleForReading.closeFile()
    }
    task.standardOutput = outputPipe
    
    do {
        try task.run()
    } catch let error {
        print("\(error.localizedDescription)")
        return nil
    }
    
    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
    let output = String(decoding: outputData, as: UTF8.self)
    
    if output.isEmpty {
        return nil
    }
    
    return output.trimmingCharacters(in: .newlines)
}

func createAlert(level: NSAlert.Style = .warning, title: LocalizedStringResource, message: LocalizedStringResource,
                 button1: LocalizedStringResource, button2: LocalizedStringResource? = nil, width: Int? = nil) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = String(localized: title)
    alert.informativeText = String(localized: message)
    alert.addButton(withTitle: String(localized: button1))
    if let button2 { alert.addButton(withTitle: String(localized: button2)) }
    alert.alertStyle = level
    if let width = width {
        alert.accessoryView = NSView(frame: NSMakeRect(0, 0, Double(width), 0))
    }
    return alert
}

extension Bundle {
    var appName: String {
        let appName = self.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                     ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
                     ?? "Unknown App Name"
        return appName
    }
}

extension String {
    var deletingPathExtension: String {
        return (self as NSString).deletingPathExtension
    }
    var pathExtension: String {
        return (self as NSString).pathExtension
    }
    var lastPathComponent: String {
        return (self as NSString).lastPathComponent
    }
    var url: URL { return URL(fileURLWithPath: self) }
}

extension NSMenuItem {
    func performAction() {
        guard let menu else {
            return
        }
        menu.performActionForItem(at: menu.index(of: self))
    }
}

extension NSImage {
    /// Captures a region of the screen (Cocoa global coordinates) with ScreenCaptureKit,
    /// leaving out this app's own windows so the magnifier never captures itself.
    /// Replaces a CGWindowList full-screen grab, which macOS 26 no longer allows.
    static func captureScreenRegion(_ region: NSRect) async -> NSImage? {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: region.midX, y: region.midY)) }),
              let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == screen.displayID }) else { return nil }
        let ownApps = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        let config = SCStreamConfiguration()
        // sourceRect is in the display's points with a top-left origin.
        config.sourceRect = CGRect(x: region.minX - screen.frame.minX,
                                   y: screen.frame.maxY - region.maxY,
                                   width: region.width, height: region.height)
        config.width = Int(region.width * screen.backingScaleFactor)
        config.height = Int(region.height * screen.backingScaleFactor)
        config.showsCursor = false
        guard let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else { return nil }
        return NSImage(cgImage: cgImage, size: region.size)
    }
    
    func saveToFile(_ url: URL, type: NSBitmapImageRep.FileType = .png) {
        if let tiffData = self.tiffRepresentation,
           let imageRep = NSBitmapImageRep(data: tiffData) {
            let pngData = imageRep.representation(using: type, properties: [:])
            do {
                try pngData?.write(to: url)
            } catch {
                print("Error saving image: \(error.localizedDescription)")
            }
        }
    }
    
    func trim(rect: CGRect) -> NSImage {
        let result = NSImage(size: rect.size)
        result.lockFocus()

        let destRect = CGRect(origin: .zero, size: result.size)
        self.draw(in: destRect, from: rect, operation: .copy, fraction: 1.0)

        result.unlockFocus()
        return result
    }
}

class NNSWindow: NSWindow {
    override var canBecomeKey: Bool {
        return true
    }
}

struct FixedLengthArray<T> {
    private var array: [T] = []
    private let maxLength: Int

    init(maxLength: Int) {
        self.maxLength = maxLength
    }

    mutating func append(_ element: T) {
        if array.count >= maxLength {
            array.removeFirst()
        }
        array.append(element)
    }

    func getArray() -> [T] {
        return array
    }
}

enum AudioQuality: Int { case normal = 128, good = 192, high = 256, extreme = 320 }

enum AudioFormat: String { case aac, alac, flac, opus, mp3 }

enum VideoFormat: String { case mov, mp4 }

enum PixFormat: String { case delault, yuv420p8v, yuv420p8f, yuv420p10v, yuv420p10f, bgra32 }

enum ColSpace: String { case delault, srgb, p3, bt709, bt2020 }

enum Encoder: String { case h264, h265 }

enum StreamType: Int { case screen, window, windows, application, screenarea, systemaudio, idevice, camera }

enum BackgroundType: String { case wallpaper, clear, black, white, red, green, yellow, orange, gray, blue, custom }

/// Refreshes ScreenCaptureKit's shareable content, then runs `action` on the main thread.
func withFreshContent(_ action: @escaping () -> Void) {
    SCContext.updateAvailableContent { DispatchQueue.main.async(execute: action) }
}
