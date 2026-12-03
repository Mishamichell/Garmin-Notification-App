//
//  OnboardingView.swift
//  GarminDisconnectNotify
//
//  初回起動時に 通知・Bluetooth・位置情報 の許可をもらう。
//

import SwiftUI
import CoreLocation

struct OnboardingView: View {
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @EnvironmentObject private var monitor: DeviceMonitor
    @EnvironmentObject private var location: LocationProvider
    @EnvironmentObject private var notifications: NotificationManager

    @State private var showPicker = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "applewatch.radiowaves.left.and.right")
                            .font(.system(size: 56))
                            .foregroundStyle(.tint)
                        Text("ウォッチの置き忘れを\nすぐにお知らせ")
                            .font(.largeTitle.bold())
                        Text("Garmin ウォッチとの Bluetooth 接続が切れた瞬間に通知します。離れた時刻と場所も記録するので、どこに置いてきたかすぐ分かります。")
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 12) {
                        PermissionRow(
                            icon: "bell.badge.fill",
                            title: "通知",
                            detail: "置き忘れたときにお知らせします",
                            state: notificationState,
                            action: { Task { await notifications.requestAuthorization() } })

                        PermissionRow(
                            icon: "dot.radiowaves.left.and.right",
                            title: "Bluetooth",
                            detail: "ウォッチとの接続を見守ります",
                            state: bluetoothState,
                            action: { monitor.start() })

                        PermissionRow(
                            icon: "location.fill",
                            title: "位置情報（常に許可）",
                            detail: "画面を閉じていても、離れた場所を記録できます。位置情報は端末内にのみ保存されます。",
                            state: locationState,
                            action: { location.requestPermission() })
                    }

                    Button {
                        monitor.start()
                        showPicker = true
                    } label: {
                        Text("ウォッチを選んで開始")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(24)
            }
            .sheet(isPresented: $showPicker) {
                NavigationStack {
                    DevicePickerView { onboardingDone = true }
                }
            }
        }
    }

    private var notificationState: PermissionRow.Status {
        switch notifications.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .granted
        case .denied: return .denied
        default: return .notAsked
        }
    }

    private var bluetoothState: PermissionRow.Status {
        switch monitor.status {
        case .idle: return .notAsked
        case .bluetoothUnauthorized: return .denied
        default: return .granted
        }
    }

    private var locationState: PermissionRow.Status {
        switch location.authorization {
        case .authorizedAlways: return .granted
        case .authorizedWhenInUse: return .partial("「常に許可」に変更")
        case .denied, .restricted: return .denied
        default: return .notAsked
        }
    }
}

struct PermissionRow: View {
    enum Status: Equatable {
        case notAsked
        case partial(String)
        case granted
        case denied
    }

    let icon: String
    let title: String
    let detail: String
    let state: Status
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 32)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding()
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var trailing: some View {
        switch state {
        case .granted:
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
        case .notAsked:
            Button("許可", action: action).buttonStyle(.bordered)
        case .partial(let label):
            Button(label, action: action).buttonStyle(.bordered).font(.caption)
        case .denied:
            Button("設定") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
    }
}
