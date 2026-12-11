//
//  MousePointer.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/21.
//
import SwiftUI
import Foundation
import Cocoa

/// The cursor highlight (docs/design-handoff, screen 04): a 56pt system-yellow circle
/// that follows the pointer and brightens while a button is held.
struct MousePointerView: View {
    @AppStorage("showMouse") private var showMouse: Bool = true
    var event: NSEvent!

    private var isPressed: Bool {
        [.rightMouseDown, .rightMouseDragged, .leftMouseDown, .leftMouseDragged, .otherMouseDown, .otherMouseDragged].contains(event.type)
    }

    var body: some View {
        let yellow = Color(nsColor: .systemYellow)
        ZStack {
            Circle()
                .fill(yellow.opacity(isPressed ? 0.55 : 0.35))
            Circle()
                .stroke(yellow.opacity(0.8), lineWidth: 2)
            if !showMouse {
                // The real pointer isn't recorded, so mark its position.
                Circle().fill(yellow).frame(width: 8, height: 8)
            }
        }
        .frame(width: 56, height: 56)
        .scaleEffect(isPressed ? 0.9 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
