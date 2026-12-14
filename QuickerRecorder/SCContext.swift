//
//  SCContext.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//

import AVFAudio
import AVFoundation
import Foundation
import ScreenCaptureKit
import UserNotifications
import SwiftLAME
import QuickerRecorderCore
import SwiftUI
import AECAudioStream

class SCContext {
    static var trimingList = [URL]()
    static var firstFrame: CMSampleBuffer?
    static var autoStop = 0
    static var recordCam = ""
    static var recordDevice = ""
    /// iPhone/iPad recording's session and its preview.
    static var captureSession: AVCaptureSession!
    static var previewSession: AVCaptureSession!
    /// The camera overlay's session, started and stopped on `cameraQueue`.
    static var cameraSession: AVCaptureSession?
    static let cameraQueue = DispatchQueue(label: "codes.kdh.QuickerRecorder.camera")
    static var filter: SCContentFilter?
    static var isMagnifierEnabled = false {
        didSet {
            // Show it at the pointer straight away, not at the next mouse event (which
            // never came while the pointer stayed over the menu bar).
            guard isMagnifierEnabled, !oldValue else { return }
            DispatchQueue.main.async {
                guard let event = NSEvent.mouseEvent(with: .mouseMoved, location: NSEvent.mouseLocation, modifierFlags: [],
                                                     timestamp: 0, windowNumber: 0, context: nil,
                                                     eventNumber: 0, clickCount: 0, pressure: 0) else { return }
                AppDelegate.shared.screenMagnifierReLocation(event: event)
            }
        }
    }
    static var saveFrame = false
    static var isPaused = false
    /// "Mute microphone" in the recording menu: silence is written instead, so the mic
    /// track keeps its timing. Reset when a recording starts.
    static var micMuted = false
    /// Whether this recording asked for the microphone, captured in prepRecord while the
    /// setting is what the caller intended (AppleScript changes it only around that call).
    static var micRequested = false
    /// Whether the microphone was actually started for this recording, and with echo
    /// cancellation. stopRecording tears down only what was started.
    static var micStarted = false
    static var aecStarted = false
    /// Mic and system audio are mixed into one track when this recording stops (and its
    /// file was named for that), decided when it starts.
    static var mixOnStop = false
    /// The audio format an audio-only recording was started in: what stopping it has to
    /// deal with, even if the setting changes meanwhile.
    static var recordingAudioFormat = AudioFormat.aac.rawValue
    /// Capture callbacks for screen and audio run here, one at a time.
    static let captureQueue = DispatchQueue(label: "codes.kdh.QuickerRecorder.capture")
    /// "Discard recording…": the stopped recording's files are deleted instead of kept,
    /// copied or opened in the trimmer. Reset when a recording starts.
    static var discardRecording = false
    static var isResume = false
    static var lastPTS: CMTime?
    static var timeOffset = CMTimeMake(value: 0, timescale: 0)
    static var screenArea: NSRect?
    /// Mic engine for the default input. Replaced for each recording (see
    /// `startMicRecording`): a reused engine could come back with a dead input and
    /// record silence.
    static var audioEngine = AVAudioEngine()
    static let AECEngine = AECAudioStream(sampleRate: 48000)
    static var backgroundColor: CGColor = CGColor.black
    static var filePath: String!
    static var filePath1: String!
    static var filePath2: String!
    static var audioFile: AVAudioFile?
    static var audioFile2: AVAudioFile?
    static var vW: AVAssetWriter!
    static var vwInput, awInput, micInput: AVAssetWriterInput!
    static var startTime: Date?
    static var timePassed: TimeInterval = 0
    static var stream: SCStream!
    static var screen: SCDisplay?
    static var window: [SCWindow]?
    static var application: [SCRunningApplication]?
    static var streamType: StreamType?
    static var availableContent: SCShareableContent?
    static let excludedApps = ["", "com.apple.dock", "com.apple.screencaptureui", "com.apple.controlcenter", "com.apple.notificationcenterui", "com.apple.systemuiserver", "com.apple.WindowManager", "dev.mnpn.Azayaka", "com.gaosun.eul", "com.pointum.hazeover", "net.matthewpalmer.Vanilla", "com.dwarvesv.minimalbar", "com.bjango.istatmenus.status"]
    
    static func updateAvailableContentSync() -> SCShareableContent? {
        let semaphore = DispatchSemaphore(value: 0)
        var result: SCShareableContent? = nil

        updateAvailableContent { content in
            result = content
            semaphore.signal()
        }

        semaphore.wait()
        return result
    }
    
    private static func updateAvailableContent(completion: @escaping (SCShareableContent?) -> Void) {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [self] content, error in
            if let error = error {
                switch error {
                case SCStreamError.userDeclined:
                    DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                        self.updateAvailableContent() {_ in}
                    }
                default:
                    print(String(localized: "Error: failed to fetch available content: "), error.localizedDescription)
                }
                completion(nil) // 在错误情况下返回 nil
                return
            }

            availableContent = content
            if let displays = content?.displays, !displays.isEmpty {
                completion(content) // 返回成功获取的 content
            } else {
                print(String(localized: "There needs to be at least one display connected!"))
                completion(nil) // 如果没有显示器连接，则返回 nil
            }
        }
    }
    
    static func updateAvailableContent(completion: @escaping () -> Void) {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { content, error in
            if let error = error {
                switch error {
                case SCStreamError.userDeclined: requestPermissions()
                default: print(String(localized: "Error: failed to fetch available content: "), error.localizedDescription)
                }
                return
            }
            availableContent = content
            assert(availableContent?.displays.isEmpty != nil, String(localized: "There needs to be at least one display connected!"))
            completion()
        }
    }
    
    static func getSelf() -> SCRunningApplication? {
        return SCContext.availableContent!.applications.first(where: { Bundle.main.bundleIdentifier == $0.bundleIdentifier })
    }
    
    static func getSelfWindows() -> [SCWindow]? {
        return SCContext.availableContent!.windows.filter( {
            guard let title = $0.title else { return false }
            return $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
            && title != String(localized: "Mouse Pointer")
            && title != String(localized: "Screen Magnifier")
            && title != String(localized: "Camera Overlayer")
            && title != String(localized: "iDevice Overlayer")
        })
    }
    
    static func getApps(isOnScreen: Bool = true, hideSelf: Bool = true) -> [SCRunningApplication] {
        var apps = [SCRunningApplication]()
        for app in getWindows(isOnScreen: isOnScreen, hideSelf: hideSelf).map({ $0.owningApplication }) {
            if !apps.contains(app!) { apps.append(app!) }
        }
        if hideSelf && ud.bool(forKey: "hideSelf") { apps = apps.filter({$0.bundleIdentifier != Bundle.main.bundleIdentifier}) }
        return apps
    }
    
    static func getWindows(isOnScreen: Bool = true, hideSelf: Bool = true) -> [SCWindow] {
        var windows = [SCWindow]()
        windows = availableContent!.windows.filter {
            guard let app =  $0.owningApplication,
                  let title = $0.title else {//, !title.isEmpty else {
                return false
            }
            return !excludedApps.contains(app.bundleIdentifier)
            && !title.contains("Item-0")
            && title != "Window"
            && $0.frame.width > 40
            && $0.frame.height > 40
        }
        if isOnScreen { windows = windows.filter({$0.isOnScreen == true}) }
        if hideSelf && ud.bool(forKey: "hideSelf") { windows = windows.filter({$0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier}) }
        return windows
    }
    
    static func getAppIcon(_ app: SCRunningApplication) -> NSImage? {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleIdentifier) {
            let icon = NSWorkspace.shared.icon(forFile: appURL.path)
            icon.size = NSSize(width: 69, height: 69)
            return icon
        }
        let icon = NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: "blank icon")
        icon!.size = NSSize(width: 69, height: 69)
        return icon
    }
    
    static func getScreenWithMouse() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        let screenWithMouse = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
        return screenWithMouse
    }
    
    static func getSCDisplayWithMouse() -> SCDisplay? {
        if let displays = availableContent?.displays {
            for display in displays {
                if let currentDisplayID = getScreenWithMouse()?.displayID {
                    if display.displayID == currentDisplayID {
                        return display
                    }
                }
            }
        }
        return nil
    }
    
    static func getFilePath(capture: Bool = false) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "y-MM-dd HH.mm.ss"
        return ud.string(forKey: "saveDirectory")! + (capture ? String(localized: "/Capturing at ") : String(localized: "/Recording at ")) + dateFormatter.string(from: Date())
    }
    
    static func updateAudioSettings(format: String = ud.string(forKey: "audioFormat") ?? "", rate: Int = 48000) -> [String : Any] {
        var audioSettings: [String : Any] = [AVSampleRateKey : rate, AVNumberOfChannelsKey : 2] // reset audioSettings
        var bitRate = ud.integer(forKey: "audioQuality") * 1000
        if rate < 44100 { bitRate = min(64000, bitRate / 2) }
        switch format {
        case AudioFormat.mp3.rawValue: fallthrough
        case AudioFormat.aac.rawValue:
            audioSettings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            audioSettings[AVEncoderBitRateKey] = bitRate
        case AudioFormat.alac.rawValue:
            audioSettings[AVFormatIDKey] = kAudioFormatAppleLossless
            audioSettings[AVEncoderBitDepthHintKey] = 16
        case AudioFormat.flac.rawValue:
            audioSettings[AVFormatIDKey] = kAudioFormatFLAC
        case AudioFormat.opus.rawValue:
            audioSettings[AVFormatIDKey] = ud.string(forKey: "videoFormat") != VideoFormat.mp4.rawValue ? kAudioFormatOpus : kAudioFormatMPEG4AAC
            audioSettings[AVEncoderBitRateKey] =  bitRate
        default:
            assertionFailure(String(localized: "unknown audio format while setting audio settings: ") + (ud.string(forKey: "audioFormat") ?? String(localized: "[no defaults]")))
        }
        return audioSettings
    }
    
    static func getBackgroundColor() -> CGColor {
        guard let color = ud.string(forKey: "background") else { return CGColor.black  }
        if color == BackgroundType.wallpaper.rawValue { return CGColor.black }
        switch color {
            case "clear": backgroundColor = CGColor.clear
            case "black": backgroundColor = CGColor.black
            case "white": backgroundColor = CGColor.white
            case "gray": backgroundColor = NSColor.systemGray.cgColor
            case "yellow": backgroundColor = NSColor.systemYellow.cgColor
            case "orange": backgroundColor = NSColor.systemOrange.cgColor
            case "green": backgroundColor = NSColor.systemGreen.cgColor
            case "blue": backgroundColor = NSColor.systemBlue.cgColor
            case "red": backgroundColor = NSColor.systemRed.cgColor
            default: backgroundColor = ud.cgColor(forKey: "userColor") ?? CGColor.black
        }
        return backgroundColor
    }
    
    static func performMicCheck() async {
        guard ud.bool(forKey: "recordMic") == true else { return }
        if await AVCaptureDevice.requestAccess(for: .audio) { return }

        ud.setValue(false, forKey: "recordMic")
        DispatchQueue.main.async {
            let alert = createAlert(title: "Permission Required",
                                                       message: "QuickerRecorder needs permission to record your microphone.",
                                                       button1: "Open Settings",
                                                       button2: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            }
        }
    }
    
    private static func requestPermissions() {
        DispatchQueue.main.async {
            let alert = createAlert(title: "Permission Required",
                                                       message: "QuickerRecorder needs screen recording permissions, even if you only intend on recording audio.",
                                                       button1: "Open Settings",
                                                       button2: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
            NSApp.terminate(self)
        }
    }
    
    static func requestCameraPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized, .restricted, .notDetermined:
            break
        case .denied:
            DispatchQueue.main.async {
                let alert = createAlert(title: "Permission Required",
                                                           message: "QuickerRecorder needs this permission to record your camera or mobile device.",
                                                           button1: "Open Settings",
                                                           button2: "Cancel")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                }
            }
        @unknown default:
            break
        }
    }
    
    static func getRecordingLength() -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.zeroFormattingBehavior = .pad
        formatter.unitsStyle = .positional
        if isPaused { return formatter.string(from: timePassed) ?? String(localized: "Unknown") }
        timePassed = Date.now.timeIntervalSince(startTime ?? Date.now)
        return formatter.string(from: timePassed) ?? String(localized: "Unknown")
    }
    
    static func pauseRecording() {
        isPaused.toggle()
        PopoverState.shared.isPaused = isPaused
        // startTime doubles as "the writer session has started" (the first video frame
        // starts both), so a pause before that frame mustn't set it: the session would
        // then never start and the next frame would be appended without one (a crash).
        if !isPaused, startTime != nil {
            isResume = true
            startTime = Date.now.addingTimeInterval(-1) - SCContext.timePassed
        }
    }
    
    static func stopRecording() {
        // Already stopped (e.g. the Stop hotkey or "Stop after" fired while the Discard
        // alert was open): finishing the writer a second time crashes.
        guard streamType != nil else { return }
        if ud.bool(forKey: "preventSleep") { SleepPreventer.shared.allowSleep() }
        autoStop = 0
        recordCam = ""
        recordDevice = ""
        isMagnifierEnabled = false
        mousePointer.orderOut(nil)
        screenMagnifier.orderOut(nil)
        AppDelegate.shared.stopGlobalMouseMonitor()

        NSApp.closeWindows(.areaOutline)
        
        if stream != nil { stream.stopCapture() }
        // From here the sample handler ignores the stream (it checks it's the current
        // one). Doing it on the capture queue waits for any sample already halfway
        // through being appended, so none is appended after the inputs are finished below.
        captureQueue.sync { stream = nil }
        lastPTS = nil // after the sync: a sample in flight could have set it again
        let micWasStarted = micStarted
        if micStarted {
            micInput?.markAsFinished()
            AudioRecorder.shared.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
            // Only if it was started: stopping an unstarted AEC unit force-unwraps nil.
            if aecStarted { try? AECEngine.stopAudioUnit() }
            micStarted = false
            aecStarted = false
        }
        if streamType != .systemaudio {
            let dispatchGroup = DispatchGroup()
            dispatchGroup.enter()
            vwInput.markAsFinished()
            awInput.markAsFinished()
            vW.finishWriting {
                if vW.status != .completed {
                    print("Video writing failed with status: \(vW.status), error: \(String(describing: vW.error))")
                    // Discarded anyway: delete what was written and don't report a failure
                    // for a file nobody wanted.
                    if !discardIfRequested(filePath.url) {
                        let err = vW.error?.localizedDescription ?? "Unknow Error"
                        showNotification(title: String(localized: "Failed to save file"), body: "\(err)", id: "quickrecorder.error.\(UUID().uuidString)")
                    }
                } else {
                    if mixOnStop {
                        if discardIfRequested(filePath.url) { dispatchGroup.leave(); return }
                        let recordedURL = filePath.url
                        mixAudioTracks(videoURL: recordedURL) { result in
                            var finalURL: URL
                            switch result {
                            case .success(let url):
                                finalURL = url
                            case .failure(let error):
                                // E.g. the mic produced nothing, so there's one audio track.
                                // Keep the recording unmixed under its normal name.
                                print("Failed to mix audio, keeping the recording as is: \(error.localizedDescription)")
                                try? fd.removeItem(at: recordedURL.deletingPathExtension()) // mixed-audio intermediate
                                finalURL = recordedURL.deletingPathExtension().deletingPathExtension()
                                try? fd.removeItem(at: finalURL) // a partial export, if any
                                if (try? fd.moveItem(at: recordedURL, to: finalURL)) == nil { finalURL = recordedURL }
                            }
                            do {
                                let url = finalURL
                                print("Exported video to \(String(describing: url.path))")
                                copyRecordingIfEnabled(url)
                                if ud.bool(forKey: "trimAfterRecord") {
                                    DispatchQueue.main.async {
                                        AppDelegate.shared.showTrimWindow(url: url)
                                    }
                                } else {
                                    showNotification(title: String(localized: "Recording Completed"), body: String(format: String(localized: "File saved to: %@"), url.path), id: "quickrecorder.completed.\(UUID().uuidString)")
                                }
                            }
                        }
                    }
                }
                dispatchGroup.leave()
            }
            dispatchGroup.wait()
        } else if micWasStarted, let writer = vW {
            let finished = DispatchGroup()
            finished.enter()
            writer.finishWriting { finished.leave() }
            finished.wait()
        }
        
        DispatchQueue.main.async {
            controlPanel.close()
            AppDelegate.shared.closeCamera()
        }
        
        audioFile = nil // close audio file
        audioFile2 = nil // close audio file2
        if streamType == .systemaudio && !discardIfRequested(filePath.url, filePath1.url) {
            if recordingAudioFormat == AudioFormat.mp3.rawValue && !micWasStarted {
                let outPutUrl = (String(filePath.dropLast(4)) + ".mp3").url
                let sourcePath: String = filePath1
                Task {
                    do {
                        try await m4a2mp3(inputUrl: sourcePath.url, outputUrl: outPutUrl)
                        try? fd.removeItem(atPath: sourcePath)
                        copyRecordingIfEnabled(outPutUrl)
                        let body = String(format: String(localized: "File saved to: %@"), outPutUrl.path.removingPercentEncoding!)
                        showNotification(title: String(localized: "Recording Completed"), body: body, id: "quickrecorder.completed.\(UUID().uuidString)")
                    } catch {
                        showNotification(title: String(localized: "Failed to save file"), body: "\(error.localizedDescription)", id: "quickrecorder.error.\(UUID().uuidString)")
                    }
                }
            } else {
                if ud.bool(forKey: "remuxAudio") && micWasStarted {
                    let fileURL = filePath.url
                    let document = try? qmaPackageHandle.load(from: fileURL)
                    if let document = document {
                        let audioPlayerManager = AudioPlayerManager()
                        audioPlayerManager.loadAudioFiles(format: document.info.format, package: fileURL, encoder: document.info.encoder, saveMP3: document.info.exportMP3)
                        audioPlayerManager.sysVol = document.info.sysVol
                        audioPlayerManager.micVol = document.info.micVol
                        let exportMP3 = document.info.exportMP3
                        let format = exportMP3 ? "mp3" : document.info.format
                        let saveURL = fileURL.deletingPathExtension().appendingPathExtension(format)
                        audioPlayerManager.saveFile(saveURL, saveAsMP3: exportMP3) { saved in
                            copyRecordingIfEnabled(saved)
                            openTrimWindowIfEnabled(saved)
                        }
                    }
                } else if micWasStarted,
                          Trim.audioOnlyEndsAsM4A(audioFormat: recordingAudioFormat) {
                    // Mic and system audio, unmixed: one .m4a with the two tracks (system
                    // first, like video recordings), rather than a .qma folder, which the
                    // trimmer can't open and the clipboard skips.
                    let package = filePath.url, system = filePath1.url, mic = filePath2.url
                    let output = package.deletingPathExtension().appendingPathExtension("m4a")
                    Task {
                        var saved = package
                        do {
                            try await joinAudioTracks(system: system, mic: mic, into: output)
                            try? fd.removeItem(at: package)
                            saved = output
                        } catch {
                            print("Couldn't join the audio tracks, keeping the .qma package: \(error.localizedDescription)")
                        }
                        finishSaving(saved)
                    }
                } else {
                    finishSaving(filePath.url)
                }
            }
        }
        
        isPaused = false
        DispatchQueue.main.async { PopoverState.shared.isPaused = false }
        hideMousePointer = false
        window = nil
        screen = nil
        startTime = nil
        AppDelegate.shared.presenterType = "OFF"
        updateStatusBar()
        
        if !mixOnStop && streamType != .systemaudio {
            if let vW = vW {
                if vW.status != .completed {
                    streamType = nil
                    return
                }
            }
            if discardIfRequested(filePath.url) {
                streamType = nil
                return
            }
            // With trimAfterRecord on, this copies the untrimmed file straight away so the
            // clipboard is still right if the trimmer is cancelled or ignored.
            copyRecordingIfEnabled(filePath.url)
            if ud.bool(forKey: "trimAfterRecord") {
                trimVideo()
            } else {
                let body = String(format: String(localized: "File saved to: %@"), filePath)
                showNotification(title: String(localized: "Recording Completed"), body: body, id: "quickrecorder.completed.\(UUID().uuidString)")
            }
        }
        
        streamType = nil
        firstFrame = nil
    }
    
    /// Undoes a recording whose capture failed to start (e.g. the window closed or a
    /// display was unplugged during the countdown): stops the mic, cancels the writer,
    /// deletes the partial file and tells the user. Otherwise the app stayed in a
    /// half-started state with the mic on and every start action blocked.
    static func abortRecording(_ error: Error) {
        if micStarted {
            AudioRecorder.shared.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
            if aecStarted { try? AECEngine.stopAudioUnit() }
            micStarted = false
            aecStarted = false
        }
        if vW?.status == .writing { vW.cancelWriting() } // not a finished writer from before
        if let path = filePath, !path.isEmpty { try? fd.removeItem(atPath: path) } // this attempt's file only
        captureQueue.sync { stream = nil } // the sample handler reads it on that queue
        autoStop = 0
        mixOnStop = false
        AppDelegate.shared.closeCameraOverlay()
        streamType = nil
        startTime = nil
        isPaused = false
        AppDelegate.shared.stopGlobalMouseMonitor()
        NSApp.closeWindows(.areaOutline)
        if ud.bool(forKey: "preventSleep") { SleepPreventer.shared.allowSleep() }
        updateStatusBar()
        showNotification(title: String(localized: "Recording couldn't start"), body: error.localizedDescription, id: "quickrecorder.error.\(UUID().uuidString)")
    }

    /// If "Discard recording…" was chosen, deletes the given files and returns true, so
    /// the caller skips keeping, copying and trimming them.
    @discardableResult
    static func discardIfRequested(_ urls: URL...) -> Bool {
        guard discardRecording else { return false }
        for url in urls { try? fd.removeItem(at: url) }
        return true
    }

    /// Puts a file on the clipboard the way Finder's ⌘C does, so pasting it into a
    /// chat app attaches the file rather than its path.
    static func copyFileToClipboard(_ url: URL) {
        let copy = {
            guard fd.fileExists(atPath: url.path) else { return }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([url as NSURL])
        }
        if Thread.isMainThread { copy() } else { DispatchQueue.main.async(execute: copy) }
    }

    /// Copies a finished recording to the clipboard if "copyToClipboard" is on.
    /// Called wherever the final file of a recording becomes known. Packages such as
    /// .qma are skipped: they are folders, so most apps cannot attach them.
    static func copyRecordingIfEnabled(_ url: URL) {
        guard ud.bool(forKey: "copyToClipboard") else { return }
        var isDirectory: ObjCBool = false
        guard fd.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else { return }
        copyFileToClipboard(url)
    }

    
    static func m4a2mp3(inputUrl: URL, outputUrl: URL) async throws {
        let progress = Progress()
        let lameEncoder = try SwiftLameEncoder(
            sourceUrl: inputUrl,
            configuration: .init(
                sampleRate: .custom(48000),
                bitrateMode: .constant(Int32(ud.integer(forKey: "audioQuality"))),
                quality: .nearBest
            ),
            destinationUrl: outputUrl,
            progress: progress // optional
        )
        try await lameEncoder.encode(priority: .userInitiated)
    }
    
    /// A finished recording's file: onto the clipboard, then the trimmer or a
    /// "Recording Completed" notification.
    static func finishSaving(_ url: URL) {
        copyRecordingIfEnabled(url)
        if !openTrimWindowIfEnabled(url) {
            let body = String(format: String(localized: "File saved to: %@"), url.path)
            showNotification(title: String(localized: "Recording Completed"), body: body, id: "quickrecorder.completed.\(UUID().uuidString)")
        }
    }

    /// Puts two audio files, system audio then mic, into one .m4a as separate tracks,
    /// without re-encoding.
    static func joinAudioTracks(system: URL, mic: URL, into output: URL) async throws {
        let joined = AVMutableComposition()
        for url in [system, mic] {
            let source = AVURLAsset(url: url)
            guard let track = try await source.loadTracks(withMediaType: .audio).first,
                  let copy = joined.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { continue }
            try copy.insertTimeRange(try await track.load(.timeRange), of: track, at: .zero)
        }
        guard joined.tracks.count == 2,
              let export = AVAssetExportSession(asset: joined, presetName: AVAssetExportPresetPassthrough)
        else { throw CocoaError(.fileWriteUnknown) }
        try? fd.removeItem(at: output)
        try await export.export(to: output, as: .m4a)
    }

    static func trimVideo() {
        openTrimWindowIfEnabled(filePath.url)
    }

    /// Whether stopping the current recording will open the trim window: the same rule as
    /// `openTrimWindowIfEnabled` gets at stop. Audio-only MP3 is recorded as .m4a and
    /// converted afterwards, so it counts as MP3.
    static var stopWillOpenTrimmer: Bool {
        Trim.stopWillOpenTrimmer(trimAfterRecord: ud.bool(forKey: "trimAfterRecord"),
                                 recordingPathExtension: filePath?.url.pathExtension,
                                 audioOnly: streamType == .systemaudio,
                                 audioFormat: streamType == .systemaudio ? recordingAudioFormat : "")
    }

    /// Opens the trim window for a finished recording if "Open trim window after
    /// recording" is on and the file can be trimmed (not MP3 or a .qma package).
    @discardableResult
    static func openTrimWindowIfEnabled(_ url: URL) -> Bool {
        guard ud.bool(forKey: "trimAfterRecord"), Trim.canTrim(pathExtension: url.pathExtension) else { return false }
        DispatchQueue.main.async { AppDelegate.shared.showTrimWindow(url: url) }
        return true
    }
    
    static func getCameras() -> [AVCaptureDevice] {
        let discoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified)
        return discoverySession.devices
    }
    
    static func getMicrophone() -> [AVCaptureDevice] {
        let discoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified)
        return discoverySession.devices.filter({ !$0.localizedName.contains("CADefaultDeviceAggregate") })
    }
    
    static func getiDevice() -> [AVCaptureDevice] {
        let discoverySession = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .muxed, position: .unspecified)
        return discoverySession.devices
    }
    
    static func getCurrentMic() -> AVCaptureDevice? {
        let deviceName = ud.string(forKey: "micDevice")
        return getMicrophone().first(where: { $0.localizedName == deviceName })
    }
    
    
    /// Shifts a buffer back by the total paused time, like video frames, so audio after a
    /// pause/resume stays in sync with the picture.
    static func offsetForPauses(_ sample: CMSampleBuffer) -> CMSampleBuffer {
        guard timeOffset.flags.contains(.valid), timeOffset.value > 0 else { return sample }
        return adjustTime(sample: sample, by: timeOffset) ?? sample
    }

    static func adjustTime(sample: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard CMSampleBufferGetFormatDescription(sample) != nil else { return nil }
        
        var timingInfo = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: Int(CMSampleBufferGetNumSamples(sample)))
        CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: timingInfo.count, arrayToFill: &timingInfo, entriesNeededOut: nil)
        
        for i in 0..<timingInfo.count {
            timingInfo[i].decodeTimeStamp = CMTimeSubtract(timingInfo[i].decodeTimeStamp, offset)
            timingInfo[i].presentationTimeStamp = CMTimeSubtract(timingInfo[i].presentationTimeStamp, offset)
        }
        
        var outSampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: sample, sampleTimingEntryCount: timingInfo.count, sampleTimingArray: &timingInfo, sampleBufferOut: &outSampleBuffer)
        
        return outSampleBuffer
    }
    
    static func showNotification(title: String, body: String, id: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = UNNotificationSound.default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error { print("Notification failed to send：\(error.localizedDescription)") }
        }
    }
    
    /// Mixes the system audio and mic tracks of a finished recording into one track, so
    /// players that only play the first audio track (most of them) play both. Calls back
    /// with the mixed file, or an error if it couldn't be mixed (e.g. the mic produced
    /// nothing, so there's only one track); the caller then keeps the recording as is.
    static func mixAudioTracks(videoURL: URL, completion: @escaping (Result<URL, Error>) -> Void) {
        showNotification(title: String(localized: "Still Processing"), body: String(localized: "Mixing audio track..."), id: "quickrecorder.processing.\(UUID().uuidString)")
        Task {
            do { completion(.success(try await mixedAudio(videoURL))) }
            catch { completion(.failure(error)) }
        }
    }

    enum MixError: LocalizedError {
        case notEnoughAudioTracks, noVideoTrack, cannotExport
        var errorDescription: String? {
            switch self {
            case .notEnoughAudioTracks: return "Not enough audio tracks found."
            case .noVideoTrack: return "Failed to get video track."
            case .cannotExport: return "Failed to create export session."
            }
        }
    }

    /// The recording is "name.ext.ext.ext". The audio tracks are mixed into an audio-only
    /// "name.ext.ext", which is then joined with the untouched video into "name.ext".
    /// Both intermediates are deleted once the final file is written.
    private static func mixedAudio(_ recordingURL: URL) async throws -> URL {
        let mixedAudioURL = recordingURL.deletingPathExtension()
        let outputURL = mixedAudioURL.deletingPathExtension()
        let fileType: AVFileType = ud.string(forKey: "videoFormat") == VideoFormat.mov.rawValue ? .mov : .mp4

        let recording = AVURLAsset(url: recordingURL)
        let duration = try await recording.load(.duration)
        let range = CMTimeRange(start: .zero, duration: duration)
        let audioTracks = try await recording.loadTracks(withMediaType: .audio)
        guard audioTracks.count > 1 else { throw MixError.notEnoughAudioTracks }
        guard let videoTrack = try await recording.loadTracks(withMediaType: .video).first else { throw MixError.noVideoTrack }

        // 1. Every audio track, at full volume, mixed down to one.
        let audioOnly = AVMutableComposition()
        var mixInputs = [AVMutableAudioMixInputParameters]()
        for track in audioTracks {
            // A mic track can start a little late or end a little early; inserting more than
            // the track has fails.
            let trackRange = try await track.load(.timeRange).intersection(range)
            guard !trackRange.isEmpty,
                  let copy = audioOnly.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { continue }
            try copy.insertTimeRange(trackRange, of: track, at: trackRange.start)
            mixInputs.append(AVMutableAudioMixInputParameters(track: copy))
        }
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = mixInputs
        guard let mixing = AVAssetExportSession(asset: audioOnly, presetName: AVAssetExportPresetHighestQuality) else { throw MixError.cannotExport }
        mixing.audioMix = audioMix
        try? fd.removeItem(at: mixedAudioURL)
        try await mixing.export(to: mixedAudioURL, as: fileType)

        // 2. The video as it was recorded, plus the mixed audio, without re-encoding.
        let mixedAudio = AVURLAsset(url: mixedAudioURL)
        let mixedTracks = try await mixedAudio.loadTracks(withMediaType: .audio)
        guard !mixedTracks.isEmpty else { throw MixError.notEnoughAudioTracks }
        let joined = AVMutableComposition()
        guard let video = joined.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw MixError.noVideoTrack }
        let videoRange = try await videoTrack.load(.timeRange).intersection(range)
        try video.insertTimeRange(videoRange, of: videoTrack, at: videoRange.start)
        for track in mixedTracks {
            guard let audio = joined.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            let mixedRange = try await track.load(.timeRange)
            try audio.insertTimeRange(CMTimeRange(start: .zero, duration: min(duration, mixedRange.duration)), of: track, at: .zero)
        }
        guard let joining = AVAssetExportSession(asset: joined, presetName: AVAssetExportPresetPassthrough) else { throw MixError.cannotExport }
        try? fd.removeItem(at: outputURL)
        try await joining.export(to: outputURL, as: fileType)

        try? fd.removeItem(at: recordingURL)
        try? fd.removeItem(at: mixedAudioURL)
        return outputURL
    }
}
