#if NIMBLE_TOOLS
import AppKit
import SwiftUI

/// Draws the icon, logo and bar states to PNG files. The build uses it for the app icon.
@MainActor
enum ArtExport {
    static func write(to folder: URL) throws {
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let suffix = scale == 2 ? "@2x" : ""
                try save(AppIcon(), scale: Double(size * scale) / 1024, to: folder.appending(path: "icon_\(size)x\(size)\(suffix).png"))
            }
        }
        try save(Logo(), scale: 1, to: folder.appending(path: "logo.png"))
        let states = [
            BarState(status: "Option + Space to talk"),
            BarState(mode: .listening, status: "Listening", heard: "Open Safari", level: 0.07),
            BarState(mode: .working, status: "Thinking…"),
            BarState(status: "I can’t see “checkout”. Say “show numbers” to pick."),
            BarState(mode: .off, status: "Connect an AI first", needsSignIn: true),
            BarState(mode: .working, status: "Setting dates"),
            BarState(status: "Needs your card", why: "Fill in the card details, then say “continue”."),
            BarState(mode: .confirming, status: "Yes, no, or a change?", question: "Click “Reserve”?",
                     facts: "9 to 11 March, 3 adults, 2 children, 280 euros"),
        ]
        let sheet = VStack(spacing: 16) {
            ForEach(states.indices, id: \.self) { BarView(state: states[$0], actions: BarActions()) }
        }.padding(24).background(Color(white: 0.78))
        try save(sheet, scale: 2, to: folder.appending(path: "bar.png"))
        let size = CGSize(width: 179, height: 32)
        let notched = VStack(spacing: 16) {
            BarView(state: BarState(notch: size, isOpen: false), actions: BarActions())
            BarView(state: BarState(mode: .listening, level: 0.07, notch: size, isOpen: false), actions: BarActions())
            ForEach(states.indices, id: \.self) { index in
                BarView(state: { var state = states[index]; state.notch = size; return state }(), actions: BarActions()).frame(width: 440, height: 190)
            }
        }.padding(24).background(Color(white: 0.78))
        try save(notched, scale: 2, to: folder.appending(path: "notch.png"))
    }

    private static func save(_ view: some View, scale: Double, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw ActionError(message: "Couldn't draw \(url.lastPathComponent)")
        }
        try data.write(to: url)
    }
}
#endif
