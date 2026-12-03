//
//  AppSettings.swift
//  GarminDisconnectNotify
//

import Foundation

/// UserDefaults のキー（@AppStorage と共有）
enum SettingsKey {
    static let onboardingDone = "app.onboardingDone"
    static let deviceID = "monitor.deviceID"
    static let deviceName = "monitor.deviceName"
    static let openLossEventID = "monitor.openLossEventID"
    /// 誤検知防止の待ち時間（秒）。0 なら即時通知。
    static let graceSeconds = "alert.graceSeconds"
    static let notifyOnReconnect = "alert.notifyOnReconnect"
}

enum AppSettings {
    static var defaults: UserDefaults { .standard }

    static var graceSeconds: Double {
        defaults.double(forKey: SettingsKey.graceSeconds)
    }

    static var notifyOnReconnect: Bool {
        defaults.object(forKey: SettingsKey.notifyOnReconnect) as? Bool ?? true
    }

    static let graceOptions: [(seconds: Double, label: String)] = [
        (0, "すぐに通知"),
        (10, "10秒待つ"),
        (30, "30秒待つ"),
        (60, "1分待つ"),
    ]
}
