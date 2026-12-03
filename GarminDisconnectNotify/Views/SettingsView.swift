//
//  SettingsView.swift
//  GarminDisconnectNotify
//

import SwiftUI
import CoreLocation

struct SettingsView: View {
    @AppStorage(SettingsKey.graceSeconds) private var graceSeconds: Double = 0
    @AppStorage(SettingsKey.notifyOnReconnect) private var notifyOnReconnect = true
    @EnvironmentObject private var notifications: NotificationManager
    @EnvironmentObject private var location: LocationProvider

    var body: some View {
        Form {
            Section {
                Picker("通知のタイミング", selection: $graceSeconds) {
                    ForEach(AppSettings.graceOptions, id: \.seconds) { option in
                        Text(option.label).tag(option.seconds)
                    }
                }
                Toggle("再接続したときも通知", isOn: $notifyOnReconnect)
            } header: {
                Text("通知")
            } footer: {
                Text("電波が一瞬途切れただけで通知が来るのが気になる場合は、待ち時間を設定してください。待ち時間内に再接続すれば通知しません。記録される時刻は常に「切れた瞬間」です。")
            }

            Section {
                Button("テスト通知を送る") {
                    Task {
                        if notifications.authorizationStatus == .notDetermined {
                            await notifications.requestAuthorization()
                        }
                        notifications.sendTest()
                    }
                }
            } footer: {
                if !notifications.timeSensitiveEnabled {
                    Text("「即時通知（Time Sensitive）」がオフです。集中モード中は通知が届かない場合があります。")
                }
            }

            Section("許可の状態") {
                LabeledContent("通知", value: notificationText)
                LabeledContent("位置情報", value: locationText)
                Button("iPhone の設定を開く") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }

            Section("プライバシー") {
                Text("位置情報と履歴はこの iPhone の中にだけ保存され、外部のサーバーには送信されません（住所の表示には Apple の地図サービスを利用します）。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("バージョン", value: Bundle.main.appVersion)
            }
        }
        .navigationTitle("設定")
    }

    private var notificationText: String {
        switch notifications.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return "許可"
        case .denied: return "オフ"
        default: return "未設定"
        }
    }

    private var locationText: String {
        switch location.authorization {
        case .authorizedAlways: return "常に許可"
        case .authorizedWhenInUse: return "使用中のみ"
        case .denied, .restricted: return "オフ"
        default: return "未設定"
        }
    }
}

extension Bundle {
    var appVersion: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "\(v) (\(b))"
    }
}
