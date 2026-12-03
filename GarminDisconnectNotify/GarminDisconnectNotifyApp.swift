//
//  GarminDisconnectNotifyApp.swift
//  GarminDisconnectNotify
//
//  Created by proken_2025a_map on 2025/07/26.
//

import SwiftUI
import UIKit

/// BLE の State Restoration に間に合わせるため、監視は画面より先に起動時点で開始する
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        NotificationManager.shared.configure()
        LocationProvider.shared.startBackgroundSupport()

        let restoredByBluetooth = launchOptions?[.bluetoothCentrals] != nil
        if restoredByBluetooth || UserDefaults.standard.bool(forKey: SettingsKey.onboardingDone) {
            DeviceMonitor.shared.start()
        }
        return true
    }
}

@main
struct GarminDisconnectNotifyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(DeviceMonitor.shared)
                .environmentObject(EventStore.shared)
                .environmentObject(LocationProvider.shared)
                .environmentObject(NotificationManager.shared)
        }
    }
}
