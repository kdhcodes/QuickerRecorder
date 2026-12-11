//
//  AreaToolbar.swift
//  QuickerRecorder
//
//  The area selector's glass toolbar and size badge. Its menus open in the overlay
//  (ToolbarMenus.swift), which owns the panel they show in.
//

import SwiftUI
import QuickerRecorderCore

// MARK: - Toolbar

/// The toolbar's menus. All are AppKit menus opened by ScreenshotOverlayView.openMenu,
/// so they open upward and clicking another one's button switches straight to it.
enum ToolbarMenu {
    case aspect, microphone, camera, timer, more
}

extension View {
    /// Records the button's frame for ToolbarMenu switching.
    func menuButtonFrame(_ menu: ToolbarMenu, in model: AreaSelectionModel) -> some View {
        background(GeometryReader { proxy in
            let frame = proxy.frame(in: .named("toolbar"))
            Color.clear
                .onAppear { model.menuButtonFrames[menu] = frame }
                .onChange(of: frame) { _, frame in model.menuButtonFrames[menu] = frame }
        })
    }
}

struct AreaToolbar: View {
    @ObservedObject var model: AreaSelectionModel

    @AppStorage("recordMic")      private var recordMic = false
    @AppStorage("recordWinSound") private var recordWinSound = true
    @AppStorage("cameraOverlay")  private var cameraOverlay = false
    @AppStorage("countdown")      private var countdown = 0
    @ObservedObject private var options = RecordingOptions.shared

    private var hasSelection: Bool { model.rect != nil }

    var body: some View {
        VStack(spacing: 10) {
            if model.showsPermissionLine {
                // Once granted, hidden but kept in the layout: the toolbar is measured once.
                permissionLine.opacity(model.hasPermission ? 0 : 1)
            }
            HStack(spacing: 8) {
                aspectMenu
                sizeField("W", value: model.rect.map { Int($0.width) }) { model.overlay?.setSize(width: CGFloat($0), height: nil) }
                sizeField("H", value: model.rect.map { Int($0.height) }) { model.overlay?.setSize(width: nil, height: CGFloat($0)) }

                Divider().frame(height: 26).padding(.horizontal, 2)

                HStack(spacing: 0) {
                    toggleButton("mic", label: "Microphone", isOn: $recordMic)
                        .onChange(of: recordMic) { _, _ in Task { await SCContext.performMicCheck() } }
                    deviceMenu("Choose microphone", .microphone)
                }
                toggleButton("speaker.wave.2", label: "System audio", isOn: $recordWinSound)
                HStack(spacing: 0) {
                    toggleButton("video", label: "Camera overlay", isOn: $cameraOverlay)
                        .onChange(of: cameraOverlay) { _, _ in AppDelegate.shared.updateCameraPreview() }
                    deviceMenu("Choose camera", .camera)
                }
                timerMenu

                Divider().frame(height: 26).padding(.horizontal, 2)

                modeButton("macwindow", label: "Record a window", help: "Record a window: click the window to record") {
                    AppDelegate.shared.start(.window)
                }
                modeButton("viewfinder", label: "Record full screen", help: "Record a whole display") {
                    AppDelegate.shared.start(.display)
                }
                Button { model.overlay?.openMenu(.more) } label: { Image(systemName: "ellipsis") }
                    .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15))
                    .menuButtonFrame(.more, in: model)
                    .accessibilityLabel(String(localized: "More"))
                    .help(String(localized: "More modes and options"))
                    .popover(isPresented: $model.showDevices, arrowEdge: .top) {
                        iDevicePopoverView(closePopover: { model.showDevices = false })
                    }

                Button("Cancel") { model.overlay?.cancel() }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .padding(.leading, 6)
                    .padding(.trailing, 4)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                    .help(String(localized: "Cancel (Esc)"))
                recordButton
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 60) // as wide as its contents, which never change width
            .glassCapsule()
        }
        .padding(12) // room for the glass shadow
        .fixedSize()
        .coordinateSpace(.named("toolbar"))
    }

    private func modeButton(_ symbol: String, label: LocalizedStringResource, help: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15))
            .disabled(!model.hasPermission)
            .accessibilityLabel(Text(label))
            .help(Text(help))
    }

    /// Shown until Screen Recording access is granted; nothing can be recorded before.
    private var permissionLine: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(.secondary)
            Text("Screen Recording permission needed")
            Button("Grant Access…") {
                // Fetching shareable content triggers the system prompt, or the app's own
                // "open System Settings" alert if access was declined before.
                scPerm = SCContext.updateAvailableContentSync() != nil
                model.hasPermission = scPerm
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
        .font(.system(size: 12))
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(height: 32)
        .glassCapsule()
        .allowsHitTesting(!model.hasPermission)
    }

    private var aspectMenu: some View {
        Button { model.overlay?.openMenu(.aspect) } label: {
            HStack(spacing: 4) {
                // Wide enough for any ratio, so the toolbar's width never changes.
                Text(model.aspect.title).monospacedDigit().frame(minWidth: 34)
                Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold))
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .menuButtonFrame(.aspect, in: model)
        .help(String(localized: "Aspect ratio"))
    }

    /// Empty until there's a box; typing a size then draws one, centred.
    private func sizeField(_ label: String, value: Int?, set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(.secondary).fixedSize()
            TextField(label, value: Binding(get: { value }, set: { if let v = $0, v > 0 { set(v) } }),
                      format: .number.grouping(.never), prompt: Text("–"))
                .textFieldStyle(.plain)
                .labelsHidden()
                .monospacedDigit()
                .frame(width: 44)
                .onSubmit { model.overlay?.focusOverlay() }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .fixedSize()
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .accessibilityLabel(label == "W" ? String(localized: "Width") : String(localized: "Height"))
    }

    /// The small chevron beside the mic and camera buttons that picks the device.
    private func deviceMenu(_ label: LocalizedStringResource, _ menu: ToolbarMenu) -> some View {
        Button { model.overlay?.openMenu(menu) } label: {
            Image(systemName: "chevron.up")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 16, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .menuButtonFrame(menu, in: model)
        .accessibilityLabel(Text(label))
        .help(Text(label))
    }

    private func toggleButton(_ symbol: String, label: LocalizedStringResource, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: { Image(systemName: symbol) }
            .buttonStyle(GlassCircleButtonStyle(diameter: 36, iconSize: 15, isSelected: isOn.wrappedValue))
            .accessibilityLabel(Text(label))
            .accessibilityValue(isOn.wrappedValue ? Text("On") : Text("Off"))
            .help(Text(label))
    }

    private var timerMenu: some View {
        Button { model.overlay?.openMenu(.timer) } label: {
            // The countdown is a badge, so the toolbar's width never changes.
            Image(systemName: "timer")
                .overlay(alignment: .topTrailing) {
                    if countdown > 0 {
                        Text("\(countdown)")
                            .font(.system(size: 8, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 12, minHeight: 12)
                            .background(Capsule().fill(Color.accentColor))
                            .offset(x: 9, y: -7)
                    }
                }
                .frame(width: 36, height: 36)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(Capsule().fill(Color.accentColor.opacity(countdown > 0 || options.stopAfter > 0 ? 0.15 : 0)))
        .menuButtonFrame(.timer, in: model)
        .accessibilityLabel(String(localized: "Countdown and stop timer"))
        .help(String(localized: "Countdown and stop timer"))
    }

    private var recordButton: some View {
        // A red record button, as in the design handoff's launcher.
        Button { model.overlay?.record() } label: {
            ZStack {
                Circle().fill(Color(nsColor: .systemRed)).frame(width: 40, height: 40)
                Circle().stroke(.white, lineWidth: 2).frame(width: 14, height: 14)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!hasSelection || !model.hasPermission)
        .opacity(hasSelection && model.hasPermission ? 1 : 0.5)
        .accessibilityLabel(String(localized: "Record"))
        .help(String(localized: "Record (Return)"))
    }
}

/// The "1280 × 720" badge above the selection's top-left corner.
struct AreaSizeBadge: View {
    @ObservedObject var model: AreaSelectionModel

    var body: some View {
        if let rect = model.rect {
            Text("\(Int(rect.width)) × \(Int(rect.height))")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(.black.opacity(0.75)))
                .fixedSize()
        }
    }
}

/// A hosting view that never takes mouse events, so the badge doesn't block dragging.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

