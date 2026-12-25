//
//  WorldApp.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import AppKit
import SwiftUI

@main
struct WorldApp: App {
    @NSApplicationDelegateAdaptor(WorldAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

/// SwiftUI's window can appear after launch finishes.
final class WorldAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first,
                !window.styleMask.contains(.fullScreen)
            else { return }
            window.toggleFullScreen(nil)
        }
    }
}
