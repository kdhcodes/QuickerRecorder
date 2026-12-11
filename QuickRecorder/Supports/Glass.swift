//
//  Glass.swift
//  QuickerRecorder
//
//  Shared Liquid Glass styling for the macOS 27 UI (see docs/design-handoff).
//  Use system glass rather than painting it, so the user's glass setting
//  (clear to tinted), contrast fixes and window corner shapes apply.
//

import SwiftUI

extension View {
    /// Glass in a capsule: the launcher bar, overlay toolbars and caption pills.
    func glassCapsule() -> some View {
        glassEffect(.regular, in: .capsule)
    }

    /// Glass in a rounded rectangle: popovers (radius 16–18) and other floating panels.
    func glassPanel(cornerRadius: CGFloat) -> some View {
        glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
}

/// A round, icon-only button for glass bars. Selected buttons get the accent tint
/// (12% light / 24% dark) and an accent glyph; unselected ones are clear with a
/// primary glyph.
struct GlassCircleButtonStyle: ButtonStyle {
    var diameter: CGFloat = 52
    var iconSize: CGFloat = 19
    var isSelected = false
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: iconSize, weight: .medium))
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(width: diameter, height: diameter)
            .background(
                Circle().fill(isSelected
                              ? AnyShapeStyle(Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.12))
                              : AnyShapeStyle(Color.primary.opacity(configuration.isPressed ? 0.10 : 0.0)))
            )
            .contentShape(Circle())
            .animation(.easeOut(duration: 0.12), value: isSelected)
    }
}
