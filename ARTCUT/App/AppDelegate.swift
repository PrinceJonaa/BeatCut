// AppDelegate.swift
// ARTCUT

import UIKit
import BackgroundTasks

class AppDelegate: NSObject, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        registerBackgroundTasks()
        return true
    }

    private func registerBackgroundTasks() {
        // TODO: Register BGProcessingTask for federated sync (WF-006)
        // BGTaskScheduler.shared.register(...)
    }
}
