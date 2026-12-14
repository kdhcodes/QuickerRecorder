//
//  VideoEditor.swift
//  QuickerRecorder
//
//  The trim window (docs/design-handoff, screen 05): opens after a recording stops,
//  with the recording already on the clipboard. Audio-only recordings get the same
//  window with a waveform in place of the video.
//  - Esc (or closing the window) keeps the original as it is.
//  - Save trims to the yellow range, replaces the file and puts it on the clipboard.
//  - Copy puts the kept range on the clipboard without changing the file.
//

import SwiftUI
import AVKit
import QuickerRecorderCore
import AVFoundation
import Combine
import UniformTypeIdentifiers

// MARK: - Opening

extension AppDelegate {
    /// Opens the trim window for a video, or brings forward the one already open for it.
    func showTrimWindow(url: URL) {
        if let existing = NSApp.windows.first(where: { $0.representedURL == url && $0.isVisible }) {
            DockPolicy.shared.willShowWindow()
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let model = TrimModel(url: url)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 640),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = url.lastPathComponent
        window.representedURL = url
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 760, height: 560)
        window.contentView = NSHostingView(rootView: TrimView(model: model))
        if let screen = SCContext.getScreenWithMouse() ?? NSScreen.main {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.midX - 500, y: frame.midY - 320))
        }
        model.attach(to: window)
        SCContext.trimingList.append(url)
        // Stop is usually clicked in the menu bar or via a hotkey, so the app isn't
        // active and the window wouldn't get the keyboard (Space, Esc, Return) otherwise.
        DockPolicy.shared.willShowWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Model

struct Waveform: Identifiable {
    let id = UUID()
    let label: String
    let color: Color
    /// 0...1 per bucket, across the whole duration.
    let levels: [Float]
}

final class TrimModel: ObservableObject {
    enum ClipboardContents { case none, original, trimmed, gif }

    let url: URL
    let asset: AVURLAsset
    let player: AVPlayer
    weak var window: NSWindow?
    /// The Share button, which the share picker is anchored to.
    weak var shareAnchor: NSView?

    @Published var duration: Double = 0
    @Published var current: Double = 0
    @Published var keepStart: Double = 0
    @Published var keepEnd: Double = 0
    @Published var isPlaying = false
    @Published var isMuted = false
    @Published var subtitle = ""
    @Published var thumbnails: [CGImage] = []
    @Published var waveforms: [Waveform] = []
    @Published var clipboard: ClipboardContents = .none
    /// False for audio-only recordings: the waveform stands in for the video.
    @Published var hasVideo = true
    /// Briefly true after Copy, to show a checkmark on the button.
    @Published var justCopied = false
    @Published var justCopiedGIF = false
    private var copiedGIFReset: DispatchWorkItem?
    private var copiedReset: DispatchWorkItem?
    /// A short description of work in progress ("Saving…"), which disables the buttons.
    @Published var busy: String?

    /// Shortest range that can be kept, in seconds.
    let minimumLength = Trim.minimumLength

    private var timeObserver: Any?
    private var keyMonitor: Any?
    private var closeObserver: Any?
    private var cancellables = Set<AnyCancellable>()

    init(url: URL) {
        self.url = url
        asset = AVURLAsset(url: url)
        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        let copied = NSPasteboard.general.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        clipboard = copied.contains(where: { $0.standardizedFileURL == url.standardizedFileURL }) ? .original : .none
    }

    var isTrimmed: Bool { keepStart > 0.05 || keepEnd < duration - 0.05 }
    var title: String { url.deletingPathExtension().lastPathComponent }

    // MARK: Lifecycle

    func attach(to window: NSWindow) {
        self.window = window
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            guard let self else { return }
            current = time.seconds
            // Play only the kept range.
            if isPlaying && current >= keepEnd {
                player.pause()
                seek(to: keepEnd)
            }
        }
        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in self?.isPlaying = status == .playing }
            .store(in: &cancellables)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) ?? event
        }
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            self?.detach()
        }
        Task { @MainActor in await load() }
    }

    private func detach() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        timeObserver = nil
        keyMonitor = nil
        closeObserver = nil
        cancellables.removeAll()
        player.replaceCurrentItem(with: nil)
        SCContext.trimingList.removeAll(where: { $0 == url })
    }

    @MainActor
    private func load() async {
        guard let length = try? await asset.load(.duration), length.seconds.isFinite else { return }
        duration = length.seconds
        keepEnd = duration

        var parts = [String]()
        hasVideo = !((try? await asset.loadTracks(withMediaType: .video)) ?? []).isEmpty
        if let video = try? await asset.loadTracks(withMediaType: .video).first,
           let (size, fps, transform) = try? await video.load(.naturalSize, .nominalFrameRate, .preferredTransform) {
            let shown = size.applying(transform)
            parts.append("\(Int(abs(shown.width))) × \(Int(abs(shown.height)))")
            if fps > 0 { parts.append("\(Int(fps.rounded())) fps") }
        }
        parts.append(Self.format(duration, tenths: false))
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        switch audioTracks.count {
        case 0: parts.append(String(localized: "No audio"))
        case 1: parts.append(String(localized: "Audio"))
        default: parts.append(String(localized: "Mic + System audio"))
        }
        subtitle = parts.joined(separator: " · ")

        if hasVideo { Task { @MainActor in thumbnails = await makeThumbnails() } }
        Task { @MainActor in waveforms = await makeWaveforms(audioTracks) }
    }

    // MARK: Filmstrip and waveforms

    private func makeThumbnails(count: Int = 12) async -> [CGImage] {
        guard duration > 0 else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 112)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        var images = [CGImage]()
        for index in 0..<count {
            let time = CMTime(seconds: duration * (Double(index) + 0.5) / Double(count), preferredTimescale: 600)
            if let image = try? await generator.image(at: time).image { images.append(image) }
        }
        return images
    }

    /// One waveform per audio track. Recordings write system audio first and the
    /// microphone second; with "Record microphone to main track" there's one track.
    private func makeWaveforms(_ tracks: [AVAssetTrack]) async -> [Waveform] {
        let asset = self.asset
        let levels = await withTaskGroup(of: (Int, [Float]).self) { group in
            for (index, track) in tracks.enumerated() {
                group.addTask { (index, Self.levels(of: track, in: asset, buckets: 240)) }
            }
            var result = [Int: [Float]]()
            for await (index, values) in group { result[index] = values }
            return result
        }
        if tracks.count >= 2 {
            return [Waveform(label: String(localized: "Microphone"), color: .blue, levels: levels[1] ?? []),
                    Waveform(label: String(localized: "System"), color: .purple, levels: levels[0] ?? [])]
        }
        return tracks.isEmpty ? [] : [Waveform(label: String(localized: "Audio"), color: .blue, levels: levels[0] ?? [])]
    }

    /// Peak level per bucket (0...1, square-root scaled so quiet speech still shows).
    private static func levels(of track: AVAssetTrack, in asset: AVAsset, buckets: Int) -> [Float] {
        guard let reader = try? AVAssetReader(asset: asset) else { return [] }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        guard reader.startReading() else { return [] }

        // A peak per decoded buffer first (memory stays small), then fold into buckets.
        var chunkPeaks = [Int16]()
        while let sample = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            guard length >= 2 else { continue }
            var data = [Int16](repeating: 0, count: length / 2)
            let status = data.withUnsafeMutableBytes {
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else { continue }
            chunkPeaks.append(data.reduce(0) { max($0, $1 == .min ? .max : abs($1)) })
        }
        guard !chunkPeaks.isEmpty else { return [] }
        let count = min(buckets, chunkPeaks.count)
        return (0..<count).map { bucket in
            let start = bucket * chunkPeaks.count / count
            let end = max(start + 1, (bucket + 1) * chunkPeaks.count / count)
            let peak = chunkPeaks[start..<end].max() ?? 0
            return sqrt(Float(peak) / Float(Int16.max))
        }
    }

    // MARK: Playback

    func togglePlay() {
        if isPlaying {
            player.pause()
        } else {
            if current < keepStart || current >= keepEnd - 0.05 { seek(to: keepStart) }
            player.play()
        }
    }

    func toggleMute() {
        isMuted.toggle()
        player.isMuted = isMuted
    }

    func seek(to seconds: Double) {
        let clamped = min(max(seconds, 0), duration)
        current = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setStart(_ seconds: Double) {
        keepStart = Trim.start(seconds, end: keepEnd, minimumLength: minimumLength)
        seek(to: keepStart)
    }

    func setEnd(_ seconds: Double) {
        keepEnd = Trim.end(seconds, start: keepStart, duration: duration, minimumLength: minimumLength)
        seek(to: keepEnd)
    }

    // MARK: Keys

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window, busy == nil else { return event }
        let command = event.modifierFlags.contains(.command)
        // Letters by the character typed, so I, O and S follow the keyboard layout.
        let character = event.charactersIgnoringModifiers?.lowercased() ?? ""
        switch (event.keyCode, character, command) {
        case (53, _, false): window.close()                              // Esc: keep the original
        case (49, _, false): togglePlay()                                // Space
        case (36, _, false), (76, _, false), (_, "s", true): save()      // Return, Enter, ⌘S
        case (51, _, true): moveToTrash()                                // ⌘⌫
        case (_, "i", false): setStart(current)                          // I
        case (_, "o", false): setEnd(current)                            // O
        default: return event
        }
        return nil
    }

    // MARK: Actions

    /// Trims to the kept range, replaces the file and puts it on the clipboard.
    func save() {
        guard busy == nil else { return }
        player.pause()
        guard isTrimmed else {
            SCContext.copyRecordingIfEnabled(url)
            window?.close()
            return
        }
        busy = String(localized: "Saving…")
        Task { @MainActor in
            let temporary = url.deletingLastPathComponent()
                .appendingPathComponent(".\(UUID().uuidString).\(url.pathExtension)")
            do {
                try await exportKeptRange(to: temporary)
                player.replaceCurrentItem(with: nil) // let go of the file before replacing it
                _ = try fd.replaceItemAt(url, withItemAt: temporary)
                SCContext.copyRecordingIfEnabled(url)
                window?.close()
            } catch {
                try? fd.removeItem(at: temporary)
                player.replaceCurrentItem(with: AVPlayerItem(asset: AVURLAsset(url: url)))
                busy = nil
                showError(String(localized: "Couldn't save the trimmed recording."), error)
            }
        }
    }

    /// Writes the kept range to a new file and puts that on the clipboard.
    func saveAs() {
        guard busy == nil, let window else { return }
        player.pause()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.lastPathComponent
        if let type = UTType(filenameExtension: url.pathExtension) { panel.allowedContentTypes = [type] }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let destination = panel.url else { return }
            busy = String(localized: "Saving…")
            Task { @MainActor in
                do {
                    if fd.fileExists(atPath: destination.path) { try fd.removeItem(at: destination) }
                    if self.isTrimmed {
                        try await self.exportKeptRange(to: destination)
                    } else {
                        try fd.copyItem(at: self.url, to: destination)
                    }
                    SCContext.copyRecordingIfEnabled(destination)
                    self.window?.close()
                } catch {
                    self.busy = nil
                    self.showError(String(localized: "Couldn't save the recording."), error)
                }
            }
        }
    }

    /// Puts the kept range on the clipboard (as a file) without changing the recording.
    func copy() {
        guard busy == nil else { return }
        guard isTrimmed else {
            SCContext.copyFileToClipboard(url)
            clipboard = .original
            showCopied()
            return
        }
        busy = String(localized: "Copying…")
        Task { @MainActor in
            do {
                let copyURL = try await exportKeptRangeToTemporaryFile()
                SCContext.copyFileToClipboard(copyURL)
                clipboard = .trimmed
                showCopied()
            } catch {
                showError(String(localized: "Couldn't copy the trimmed clip."), error)
            }
            busy = nil
        }
    }

    /// Puts the kept range on the clipboard as a looping GIF (as a file, like Copy).
    func copyAsGIF() {
        guard busy == nil, hasVideo else { return }
        busy = String(localized: "Making GIF…")
        let start = keepStart, end = keepEnd, trimmed = isTrimmed
        Task { @MainActor in
            do {
                let folder = URL(fileURLWithPath: tempSaveDirectory, isDirectory: true)
                try fd.createDirectory(at: folder, withIntermediateDirectories: true)
                let gif = folder.appendingPathComponent(trimmed ? "\(title) (trimmed).gif" : "\(title).gif")
                try? fd.removeItem(at: gif)
                try await GifMaker.make(from: asset, start: start, end: end, to: gif)
                SCContext.copyFileToClipboard(gif)
                clipboard = .gif
                copiedGIFReset?.cancel()
                justCopiedGIF = true
                let reset = DispatchWorkItem { [weak self] in self?.justCopiedGIF = false }
                copiedGIFReset = reset
                DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: reset)
            } catch {
                showError(String(localized: "Couldn't make the GIF."), error)
            }
            busy = nil
        }
    }

    private func showCopied() {
        copiedReset?.cancel()
        justCopied = true
        let reset = DispatchWorkItem { [weak self] in self?.justCopied = false }
        copiedReset = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: reset)
    }

    /// Shares the kept range (the whole file if it isn't trimmed).
    func share() {
        guard busy == nil else { return }
        busy = isTrimmed ? String(localized: "Preparing…") : nil
        Task { @MainActor in
            do {
                let item = isTrimmed ? try await exportKeptRangeToTemporaryFile() : url
                busy = nil
                guard let anchor = shareAnchor else { return }
                NSSharingServicePicker(items: [item]).show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
            } catch {
                busy = nil
                showError(String(localized: "Couldn't prepare the clip for sharing."), error)
            }
        }
    }

    func moveToTrash() {
        guard busy == nil else { return }
        player.pause()
        player.replaceCurrentItem(with: nil)
        // Don't leave a pasteable file on the clipboard that's about to be in the Trash.
        let copied = NSPasteboard.general.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        if copied.contains(where: { $0.standardizedFileURL == url.standardizedFileURL }) {
            NSPasteboard.general.clearContents()
        }
        NSWorkspace.shared.recycle([url]) { _, _ in }
        window?.close()
    }

    // MARK: Export

    private func exportKeptRange(to destination: URL) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw CocoaError(.fileWriteUnknown)
        }
        session.timeRange = CMTimeRange(start: CMTime(seconds: keepStart, preferredTimescale: 600),
                                        end: CMTime(seconds: keepEnd, preferredTimescale: 600))
        try await session.export(to: destination, as: Self.fileType(for: url))
    }

    /// Whether a file of this kind can be trimmed here (AVFoundation can't write MP3).
    static func canTrim(_ url: URL) -> Bool { Trim.canTrim(pathExtension: url.pathExtension) }

    /// "<name> (trimmed).<ext>" in the temporary recordings folder, replacing an older one.
    private func exportKeptRangeToTemporaryFile() async throws -> URL {
        let folder = URL(fileURLWithPath: tempSaveDirectory, isDirectory: true)
        try fd.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent("\(title) (trimmed).\(url.pathExtension)")
        if fd.fileExists(atPath: destination.path) { try fd.removeItem(at: destination) }
        try await exportKeptRange(to: destination)
        return destination
    }

    private static func fileType(for url: URL) -> AVFileType {
        switch url.pathExtension.lowercased() {
        case "mov": return .mov
        case "m4v": return .m4v
        case "m4a": return .m4a
        default: return .mp4
        }
    }

    private func showError(_ message: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = error.localizedDescription
        if let window { alert.beginSheetModal(for: window) } else { alert.runModal() }
    }

    // MARK: Formatting

    /// "1:58.2", or "1:58" without tenths.
    static func format(_ seconds: Double, tenths: Bool = true) -> String { Trim.format(seconds, tenths: tenths) }
}

// MARK: - Views

struct TrimView: View {
    @ObservedObject var model: TrimModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                if model.hasVideo {
                    PlayerLayerView(player: model.player)
                        .background(Color.black)
                } else {
                    Image(systemName: "waveform")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.primary.opacity(0.05))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .frame(minHeight: 220, maxHeight: .infinity)
            .padding(.horizontal, 24)
            transport
                .padding(.horizontal, 24)
                .padding(.top, 14)
            TrimTimeline(model: model)
                .frame(height: 64)
                .padding(.horizontal, 24)
                .padding(.top, 6)
            // Audio only with one track: the timeline already shows it.
            if !model.waveforms.isEmpty && (model.hasVideo || model.waveforms.count > 1) {
                VStack(spacing: 6) {
                    ForEach(model.waveforms) { waveform in
                        HStack(spacing: 12) {
                            Text(waveform.label)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 76, alignment: .leading)
                            WaveformView(waveform: waveform, model: model)
                                .frame(height: 22)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
            }
            Spacer(minLength: 14)
            bottomBar
        }
        .frame(minWidth: 760, minHeight: 560)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text(model.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.leading, 80) // clear of the traffic lights
            Spacer()
            Button(action: model.share) { Image(systemName: "square.and.arrow.up") }
                .buttonStyle(GlassCircleButtonStyle(diameter: 32, iconSize: 14))
                .background(ShareAnchor(model: model))
                .accessibilityLabel(String(localized: "Share"))
                .help(String(localized: "Share"))
        }
        .disabled(model.busy != nil)
        .padding(.trailing, 16)
        .frame(height: 56)
    }

    private var transport: some View {
        HStack(spacing: 10) {
            Button(action: model.togglePlay) { Image(systemName: model.isPlaying ? "pause.fill" : "play.fill") }
                .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 14))
                .accessibilityLabel(model.isPlaying ? String(localized: "Pause") : String(localized: "Play"))
                .help(String(localized: "Play or pause (Space)"))
            Text(TrimModel.format(model.current))
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
            Text("/ \(TrimModel.format(model.duration))")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
            Button(action: model.toggleMute) { Image(systemName: model.isMuted ? "speaker.slash" : "speaker.wave.2") }
                .buttonStyle(GlassCircleButtonStyle(diameter: 32, iconSize: 13, isSelected: model.isMuted))
                .accessibilityLabel(model.isMuted ? String(localized: "Unmute") : String(localized: "Mute"))
                .help(model.isMuted ? String(localized: "Unmute") : String(localized: "Mute"))
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider()
            // Labels where they fit; in long languages at narrow widths, the trash and copy
            // buttons drop to their icons (their tooltips still say what they do).
            ViewThatFits(in: .horizontal) {
                bottomRow(compact: false)
                bottomRow(compact: true)
            }
            .disabled(model.busy != nil)
            .padding(.horizontal, 20)
            .frame(height: 64)
        }
    }

    private func bottomRow(compact: Bool) -> some View {
        HStack(spacing: 12) {
            Button(role: .destructive, action: model.moveToTrash) {
                Label("Move to Trash", systemImage: "trash").compactLabel(compact)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color(nsColor: .systemRed))
            .help(String(localized: "Move to Trash (⌘⌫)"))
            Spacer(minLength: 8)
            if let busy = model.busy {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(busy)
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            // Copying sits with saving: in this window, copying is the usual outcome.
            Button(action: model.copy) {
                Label(model.justCopied ? String(localized: "Copied") : String(localized: "Copy"),
                      systemImage: model.justCopied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
                    .compactLabel(compact)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .help(model.isTrimmed ? String(localized: "Copy the trimmed clip") : String(localized: "Copy the recording"))
            Button(action: model.copyAsGIF) {
                Label(model.justCopiedGIF ? String(localized: "Copied") : String(localized: "Copy as GIF"),
                      systemImage: model.justCopiedGIF ? "checkmark" : "photo.stack")
                    .contentTransition(.symbolEffect(.replace))
                    .compactLabel(compact)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .disabled(!model.hasVideo)
            .help(model.isTrimmed ? String(localized: "Copy the trimmed clip as a GIF") : String(localized: "Copy as GIF"))
            Divider().frame(height: 24)
            Button("Save As…", action: model.saveAs)
                .buttonStyle(.glass)
                .controlSize(.large)
            Button("Save", action: model.save)
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .help(String(localized: "Trim, replace the recording and copy it (Return)"))
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    /// Icon only when `compact`, for the trim window's bottom bar.
    @ViewBuilder func compactLabel(_ compact: Bool) -> some View {
        if compact { labelStyle(.iconOnly) } else { self }
    }
}

/// The filmstrip with the yellow kept range and the playhead. The handles sit outside
/// the kept range, so their inner edges mark where it starts and ends, and the
/// playhead lines up with an inner edge at either end. The strip is inset by a
/// handle's width on each side to leave them room.
struct TrimTimeline: View {
    @ObservedObject var model: TrimModel

    private let stripHeight: CGFloat = 56
    private let handleWidth: CGFloat = 14
    private let yellow = Color(nsColor: .systemYellow)

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let inner = max(1, width - handleWidth * 2)
            let startX = x(for: model.keepStart, inner: inner)
            let endX = x(for: model.keepEnd, inner: inner)
            let playX = x(for: model.current, inner: inner)
            ZStack(alignment: .topLeading) {
                // Filmstrip (a waveform for audio), scrubbed by dragging anywhere on it.
                filmstrip(width: inner)
                    .frame(width: inner, height: stripHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .offset(x: handleWidth, y: 8)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(space)).onChanged { value in
                        model.player.pause()
                        model.seek(to: time(for: value.location.x, inner: inner))
                    })

                // Outside the kept range is dimmed.
                Rectangle().fill(.black.opacity(0.55))
                    .frame(width: max(0, startX - handleWidth), height: stripHeight)
                    .offset(x: handleWidth, y: 8)
                    .allowsHitTesting(false)
                Rectangle().fill(.black.opacity(0.55))
                    .frame(width: max(0, width - handleWidth - endX), height: stripHeight)
                    .offset(x: endX, y: 8)
                    .allowsHitTesting(false)

                // The kept range: a yellow frame whose ends are the grab handles.
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(yellow, lineWidth: 3)
                    .frame(width: endX - startX + handleWidth * 2, height: stripHeight)
                    .offset(x: startX - handleWidth, y: 8)
                    .allowsHitTesting(false)
                handle(leading: true, at: startX - handleWidth, inner: inner)
                handle(leading: false, at: endX, inner: inner)

                // Playhead: a white line with a knob, 24pt wide to grab.
                VStack(spacing: 0) {
                    Circle().fill(.white).frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.3), radius: 1)
                    Rectangle().fill(.white).frame(width: 2, height: stripHeight + 2)
                        .shadow(color: .black.opacity(0.3), radius: 1)
                }
                .frame(width: 24)
                .contentShape(Rectangle())
                .offset(x: playX - 12, y: 0)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(space)).onChanged { value in
                    model.player.pause()
                    model.seek(to: time(for: value.location.x, inner: inner))
                })
                .accessibilityLabel(String(localized: "Playhead"))
            }
            .coordinateSpace(name: space)
        }
    }

    private let space = "trimTimeline"

    @ViewBuilder
    private func filmstrip(width: CGFloat) -> some View {
        if !model.hasVideo, let waveform = model.waveforms.first {
            WaveformView(waveform: waveform, model: model)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.08))
        } else if model.thumbnails.isEmpty {
            Rectangle().fill(Color.primary.opacity(0.08))
        } else {
            HStack(spacing: 0) {
                ForEach(Array(model.thumbnails.enumerated()), id: \.offset) { _, image in
                    Image(decorative: image, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: width / CGFloat(model.thumbnails.count), height: stripHeight)
                        .clipped()
                }
            }
        }
    }

    /// A handle's left edge is at `x`. Dragging moves its inner edge with the pointer,
    /// allowing for where on the handle it was grabbed (about its middle).
    private func handle(leading: Bool, at x: CGFloat, inner: CGFloat) -> some View {
        UnevenRoundedRectangle(cornerRadii: leading
                               ? .init(topLeading: 9, bottomLeading: 9)
                               : .init(bottomTrailing: 9, topTrailing: 9))
            .fill(yellow)
            .overlay(Capsule().fill(.black.opacity(0.55)).frame(width: 2, height: 16))
            .frame(width: handleWidth, height: stripHeight)
            .offset(x: x, y: 8)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(space)).onChanged { value in
                model.player.pause()
                let edge = value.location.x + (leading ? handleWidth / 2 : -handleWidth / 2)
                let seconds = time(for: edge, inner: inner)
                if leading { model.setStart(seconds) } else { model.setEnd(seconds) }
            })
            .accessibilityLabel(leading ? String(localized: "Trim start") : String(localized: "Trim end"))
            .accessibilityValue(TrimModel.format(leading ? model.keepStart : model.keepEnd))
            .help(leading ? String(localized: "Drag to set where the clip starts (I)") : String(localized: "Drag to set where the clip ends (O)"))
    }

    /// Position in the timeline of a time: from the left handle's inner edge (the
    /// strip's start) to the right handle's.
    private func x(for seconds: Double, inner: CGFloat) -> CGFloat {
        layout(inner).x(for: seconds)
    }

    private func time(for x: CGFloat, inner: CGFloat) -> Double {
        layout(inner).time(at: x)
    }

    private func layout(_ inner: CGFloat) -> TrimTimelineLayout {
        TrimTimelineLayout(width: inner + handleWidth * 2, handleWidth: handleWidth, duration: model.duration)
    }
}

/// One audio track's levels as bars; bars outside the kept range fade.
struct WaveformView: View {
    let waveform: Waveform
    @ObservedObject var model: TrimModel

    var body: some View {
        Canvas { context, size in
            let levels = waveform.levels
            guard !levels.isEmpty, model.duration > 0 else { return }
            let barWidth: CGFloat = 2
            let step = max(barWidth + 1.5, size.width / CGFloat(levels.count))
            let bars = Int(size.width / step)
            for bar in 0..<bars {
                let fraction = Double(bar) / Double(max(bars - 1, 1))
                let level = CGFloat(levels[min(levels.count - 1, Int(fraction * Double(levels.count)))])
                let height = max(2, level * size.height)
                let rect = CGRect(x: CGFloat(bar) * step, y: (size.height - height) / 2, width: barWidth, height: height)
                let seconds = fraction * model.duration
                let inRange = seconds >= model.keepStart && seconds <= model.keepEnd
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(waveform.color.opacity(inRange ? 1 : 0.3)))
            }
        }
        .accessibilityLabel(String(format: String(localized: "%@ waveform"), waveform.label))
    }
}

/// Shows the player's video, aspect-fit on black.
struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Records the Share button's view so the share picker can be anchored to it.
struct ShareAnchor: NSViewRepresentable {
    let model: TrimModel

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { model.shareAnchor = view }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
