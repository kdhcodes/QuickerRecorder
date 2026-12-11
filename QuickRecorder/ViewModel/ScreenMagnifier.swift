//
//  ScreenMagnifier.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/25.
//
import SwiftUI

struct ScreenMagnifier: View {
    @State var screenShot: NSImage!
    @State var scaleFactor = SCContext.getScreenWithMouse()?.backingScaleFactor ?? 1.0
    var event: NSEvent!
    
    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.clear)
                .overlay(
                    Rectangle()
                        .stroke(style: StrokeStyle(lineWidth: 2))
                        .padding(1)
                        .foregroundColor(.blue.opacity(0.5))
                )
                .background(
                    Image(nsImage: screenShot!)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: (screenShot?.size.width)!*3, height: (screenShot?.size.height)!*3)
                )
        }
    }
    
}
