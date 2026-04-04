// ARTCUTApp.swift
// ARTCUT

import SwiftUI

@main
struct ARTCUTApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            TrackPickerView()
        }
    }
}
