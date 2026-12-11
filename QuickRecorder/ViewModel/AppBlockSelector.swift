//
//  BundleSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/28.
//

import SwiftUI
import Foundation
import UniformTypeIdentifiers

/// The Excluded Apps list, laid out like System Settings lists: each app with its icon
/// and a remove (−) button on the right, and an add (+) button at the bottom left.
/// Stored under "hiddenApps" as JSON `[AppInfo]`, as upstream did (RecordEngine reads it).
struct BundleSelector: View {
    @State private var bundles = BundleSelector.load()
    @State private var isShowingFilePicker = false

    var body: some View {
        Form {
            Section {
                if bundles.isEmpty {
                    Text("No apps excluded")
                        .foregroundStyle(.secondary)
                }
                ForEach(bundles, id: \.self) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: app.icon)
                            .resizable()
                            .frame(width: 20, height: 20)
                        Text(app.name)
                        Spacer()
                        Button {
                            bundles.removeAll { $0 == app }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color(nsColor: .systemRed))
                                .frame(width: 16, height: 16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .help("Remove")
                        .accessibilityLabel(String(format: "Remove %@".local, app.name))
                    }
                }
                HStack {
                    Button {
                        isShowingFilePicker = true
                    } label: {
                        Image(systemName: "plus")
                            .frame(width: 16, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help("Add an app")
                    .accessibilityLabel("Add an app")
                    Spacer()
                }
            } footer: {
                Text("These apps are left out of full screen and area recordings. An app opened after recording starts can't be excluded.")
            }
        }
        .onChange(of: bundles) { _, bundles in
            if let encodedData = try? JSONEncoder().encode(bundles) {
                ud.set(encodedData, forKey: "hiddenApps")
            }
        }
        .fileImporter(isPresented: $isShowingFilePicker, allowedContentTypes: [.application], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                for url in urls {
                    guard let bundle = Bundle(url: url), let appID = bundle.bundleIdentifier else { continue }
                    // displayName keeps upstream's format (the bundle's file name, "Name.app").
                    let app = AppInfo(bundleID: appID, displayName: bundle.fileName)
                    if !bundles.contains(where: { $0.bundleID == appID }) {
                        bundles.append(app)
                    }
                }
            case .failure(let error):
                print("File selection failed: \(error.localizedDescription)")
            }
        }
    }

    private static func load() -> [AppInfo] {
        guard let savedData = ud.data(forKey: "hiddenApps"),
              let decodedApps = try? JSONDecoder().decode([AppInfo].self, from: savedData) else { return [] }
        return decodedApps
    }
}

struct AppInfo: Hashable, Codable {
    let bundleID: String
    let displayName: String
}

extension AppInfo {
    /// The name to show: the stored file name without ".app".
    var name: String {
        displayName.pathExtension.lowercased() == "app" ? displayName.deletingPathExtension : displayName
    }

    /// The app's icon, found by bundle ID; a generic app icon if it's no longer installed.
    var icon: NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }
}

extension Bundle {
    var bundleName: String? { return object(forInfoDictionaryKey: "CFBundleName") as? String }
    var fileName: String { return self.bundleURL.lastPathComponent }
}
