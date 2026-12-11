//
//  AVContext.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/27.
//
import AppKit
import Foundation
import AVFoundation
import UserNotifications

extension AppDelegate {
    /// Starts the camera overlay with a camera. Opening a camera takes a second or two,
    /// so the session starts on its own queue and the bubble appears once it's running.
    /// The camera has its own session; `captureSession` belongs to iPhone/iPad recording.
    func recordingCamera(with device: AVCaptureDevice) {
        SCContext.cameraQueue.async {
            let session = AVCaptureSession()
            guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                print("Failed to set up camera")
                DispatchQueue.main.async {
                    // Closed or switched to another camera while this one was failing.
                    guard SCContext.recordCam == device.localizedName else { return }
                    // No camera is showing, so the menu and the toolbar's camera toggle
                    // shouldn't say there is. Turning the toggle off also stops the preview
                    // from retrying when the permission alert closes, which would show the
                    // alert again; turning it back on tries again.
                    SCContext.recordCam = ""
                    ud.set(false, forKey: "cameraOverlay")
                    SCContext.requestCameraPermission()
                }
                return
            }
            session.addInput(input)
            session.startRunning()
            DispatchQueue.main.async {
                // Closed (or switched) while it was starting.
                guard !SCContext.recordCam.isEmpty, SCContext.recordCam == device.localizedName else {
                    SCContext.cameraQueue.async { session.stopRunning() }
                    return
                }
                if let old = SCContext.cameraSession, old !== session {
                    SCContext.cameraQueue.async { old.stopRunning() }
                }
                SCContext.cameraSession = session
                self.startCameraOverlayer()
            }
        }
    }

    /// Closes the camera overlay and turns the camera off.
    func closeCamera() {
        if camWindow.isVisible { camWindow.close() }
        camWindow.contentView = nil
        guard let session = SCContext.cameraSession else { return }
        SCContext.cameraSession = nil
        SCContext.cameraQueue.async { session.stopRunning() }
    }
}

class AVOutputClass: NSObject, AVCaptureFileOutputRecordingDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let shared = AVOutputClass()
    var output: AVCaptureMovieFileOutput!
    var dataOutput: AVCaptureVideoDataOutput!
    //var captureSession: AVCaptureSession!
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        //print(sampleBuffer.nsImage?.size)
    }
    
    public func startRecording(with device: AVCaptureDevice, mute: Bool = false, preset: AVCaptureSession.Preset = .high, didOutput: Bool = true) {
        if didOutput {
            // A new iPhone/iPad recording: don't inherit "discard" or "mute" from the last one.
            SCContext.discardRecording = false
            SCContext.micMuted = false
        }
        output = AVCaptureMovieFileOutput()
        dataOutput = AVCaptureVideoDataOutput()
        dataOutput.setSampleBufferDelegate(self, queue: .global())
        SCContext.captureSession = AVCaptureSession()
        SCContext.previewSession = AVCaptureSession()
        SCContext.captureSession.sessionPreset = preset
        SCContext.previewSession.sessionPreset = preset
        
        guard let input = try? AVCaptureDeviceInput(device: device),
              let preview = try? AVCaptureDeviceInput(device: device),
              SCContext.captureSession.canAddInput(input),
              SCContext.previewSession.canAddInput(preview),
              SCContext.captureSession.canAddOutput(output),
              SCContext.previewSession.canAddOutput(dataOutput) else {
            print("Failed to set up camera or device")
            SCContext.requestCameraPermission()
            return
        }
        
        SCContext.captureSession.addInput(input)
        SCContext.captureSession.addOutput(output)
        SCContext.previewSession.addInput(preview)
        SCContext.previewSession.addOutput(dataOutput)
        
        if mute {
            if let audioConnection = output.connection(with: .audio) {
                SCContext.captureSession.removeConnection(audioConnection)
                /*DispatchQueue.main.async {
                    let alert = createAlert(title: "No Audio Connection",
                                                               message: "Unable to get audio stream on this device, only screen content will be recorded!",
                                                               button1: "OK")
                    alert.runModal()
                }*/
            }
        }
        
        if didOutput {
            let encoderIsH265 = ud.string(forKey: "encoder") == Encoder.h265.rawValue
            let videoSettings: [String: Any] = [ AVVideoCodecKey: encoderIsH265 ? AVVideoCodecType.hevc : AVVideoCodecType.h264 ]
            guard let connection = output.connection(with: .video) else { return }
            output.setOutputSettings(videoSettings, for: connection)
            let fileEnding = ud.string(forKey: "videoFormat") ?? ""
            SCContext.filePath = "\(SCContext.getFilePath()).\(fileEnding)"
            SCContext.captureSession.startRunning()
            output.startRecording(to: SCContext.filePath.url, recordingDelegate: self)
            SCContext.streamType = StreamType.idevice
            SCContext.startTime = Date.now
        }
        
        SCContext.previewSession.startRunning()
        DispatchQueue.main.async {
            closeAllWindow(except: "Area Overlayer".local)
            updateStatusBar()
            AppDelegate.shared.startDeviceOverlayer(size: NSSize(width: 300, height: 500))
        }
    }

    public func stopRecording() {
        // Reset even if the session already ended (device unplugged or interrupted);
        // otherwise the menu bar timer kept counting and Stop did nothing.
        if output?.isRecording == true { output.stopRecording() }
        if SCContext.captureSession?.isRunning == true { SCContext.captureSession.stopRunning() }
        if SCContext.previewSession?.isRunning == true { SCContext.previewSession.stopRunning() }
        SCContext.streamType = nil
        SCContext.autoStop = 0
        SCContext.startTime = nil
        DispatchQueue.main.async {
            controlPanel.close()
            deviceWindow.close()
            updateStatusBar()
        }
    }
    
    func closePreview() {
        if deviceWindow.isVisible { deviceWindow.close() }
        if let preview = SCContext.previewSession, preview.isRunning { preview.stopRunning() }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        if SCContext.discardIfRequested(outputFileURL) { return }
        if let error, (error as NSError).userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool != true {
            SCContext.showNotification(title: "Failed to save file".local, body: error.localizedDescription, id: "quickrecorder.error.\(UUID().uuidString)")
            return
        }
        SCContext.copyRecordingIfEnabled(outputFileURL)
        if SCContext.openTrimWindowIfEnabled(outputFileURL) { return }
        let content = UNMutableNotificationContent()
        content.title = "Recording Completed".local
        content.body = String(format: "File saved to: %@".local, outputFileURL.path)
        content.sound = UNNotificationSound.default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "quickrecorder.completed.\(UUID().uuidString)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error { print("Notification failed to send：\(error.localizedDescription)") }
        }
    }
}
