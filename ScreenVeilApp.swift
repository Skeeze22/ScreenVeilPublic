//
//  ScreenVeilApp.swift
//  Screen censor
//
//  Created by Егор Грива on 15.01.2025.
//

import SwiftUI
import SwiftData
import FirebaseCore

@MainActor
private final class FirebaseApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["SCREENVEIL_PRESENTATION_PROBE_OUTPUT"] {
            Task { @MainActor in
                await PresentationProbe.run(output: URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
            return
        }
        if let path = ProcessInfo.processInfo.environment["SCREENVEIL_CAPTURE_PROBE_OUTPUT"] {
            Task { @MainActor in
                await CaptureProbe.run(output: URL(fileURLWithPath: path, isDirectory: true))
                NSApp.terminate(nil)
            }
            return
        }
        if ProcessInfo.processInfo.environment["SCREENVEIL_DISABLE_ANALYTICS"] == "1" { return }
        #endif
        guard FirebaseApp.app() == nil else {
            AppAnalytics.shared.configure()
            return
        }

        guard let options = FirebaseOptions.defaultOptions() else {
            #if DEBUG
            print("GoogleService-Info.plist is missing from the app bundle. Firebase was not configured.")
            #endif
            return
        }

        let configuredBundleID = options.bundleID
        if let currentBundleID = Bundle.main.bundleIdentifier,
           configuredBundleID != currentBundleID {
            #if DEBUG
            print("Firebase config bundle ID (\(configuredBundleID)) does not match app bundle ID (\(currentBundleID)).")
            #endif
        }

        FirebaseApp.configure()
        AppAnalytics.shared.configure()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppAnalytics.shared.startAppActiveSession()
    }

    func applicationWillResignActive(_ notification: Notification) {
        AppAnalytics.shared.endAppActiveSession(reason: "resign_active")
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppAnalytics.shared.endAppActiveSession(reason: "terminate")
    }
}




@main
struct ScreenVeilApp: App {
    @NSApplicationDelegateAdaptor(FirebaseApplicationDelegate.self) private var firebaseDelegate
    @StateObject private var runtime = ApplicationRuntime()

    var body: some Scene {
        MenuBarExtra {
            if let menu = runtime.menu, let container = runtime.persistence.container {
                StartMenuView(model: menu).modelContainer(container)
            } else {
                PersistenceFailureView(persistence: runtime.persistence)
            }
        } label: {
            if let image = statusImage { Image(nsImage: image) }
            else { Image(systemName: "rectangle.on.rectangle") }
        }
        .menuBarExtraStyle(.menu)

        Settings {
            if let container = runtime.persistence.container {
                SettingsView().modelContainer(container)
                    .environmentObject(runtime).environmentObject(runtime.subscription)
            } else { PersistenceFailureView(persistence: runtime.persistence) }
        }
    }

    private var statusImage: NSImage? {
        guard let image = NSImage(named: "StatusBarIcon")?.copy() as? NSImage else { return nil }
        let ratio = image.size.height / max(image.size.width, 1)
        image.size = NSSize(width: 18 / max(ratio, 0.1), height: 18)
        return image
    }
}
