//
//  HomeView.swift
//  GarminDisconnectNotify
//

import SwiftUI
import MapKit

struct HomeView: View {
    @EnvironmentObject private var monitor: DeviceMonitor
    @EnvironmentObject private var store: EventStore
    @EnvironmentObject private var location: LocationProvider
    @EnvironmentObject private var notifications: NotificationManager

    var body: some View {
        NavigationStack {
            List {
                Section {
                    StatusCard(status: monitor.status, deviceName: monitor.selectedDeviceName)
                        .listRowInsets(EdgeInsets())
                }

                warningsSection

                if let latest = store.latest {
                    Section("最後に離れた時刻と場所") {
                        NavigationLink {
                            EventDetailView(eventID: latest.id)
                        } label: {
                            LatestEventRow(event: latest)
                        }
                        if let url = latest.mapsURL {
                            Link(destination: url) {
                                Label("マップで経路を表示", systemImage: "figure.walk")
                            }
                        }
                    }
                }

                Section {
                    NavigationLink {
                        HistoryView()
                    } label: {
                        Label("履歴", systemImage: "clock.arrow.circlepath")
                            .badge(store.events.count)
                    }
                    NavigationLink {
                        DevicePickerView()
                    } label: {
                        Label(monitor.selectedDeviceName == nil ? "ウォッチを選ぶ" : "ウォッチを変更",
                              systemImage: "applewatch")
                    }
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("設定", systemImage: "gearshape")
                    }
                } footer: {
                    Text("アプリを App スイッチャーで上にスワイプして終了すると、監視が止まります。ホーム画面に戻るだけなら監視は続きます。")
                }
            }
            .navigationTitle("置き忘れ防止")
        }
    }

    @ViewBuilder private var warningsSection: some View {
        let notificationsOff = notifications.authorizationStatus == .denied
        let locationLimited = location.authorization != .authorizedAlways
        let preciseOff = location.accuracyAuthorization == .reducedAccuracy
        if notificationsOff || locationLimited || preciseOff {
            Section {
                if notificationsOff {
                    WarningRow(text: "通知がオフです。置き忘れても通知されません。")
                }
                if locationLimited {
                    WarningRow(text: "位置情報が「常に許可」ではないため、画面を閉じているときは場所を記録できません。")
                }
                if preciseOff {
                    WarningRow(text: "「正確な位置情報」がオフのため、場所の精度が下がります。")
                }
                Button("設定を開く") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
    }
}

private struct WarningRow: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(.orange)
    }
}

struct StatusCard: View {
    let status: DeviceMonitor.Status
    let deviceName: String?

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(color.gradient, in: Circle())
                .symbolEffect(.pulse, isActive: isAlert)
            VStack(alignment: .leading, spacing: 4) {
                Text(deviceName ?? "ウォッチ未選択")
                    .font(.headline)
                Text(title)
                    .font(.title3.bold())
                    .foregroundStyle(color)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding()
    }

    private var isAlert: Bool {
        if case .disconnected = status { return true }
        return false
    }

    private var icon: String {
        switch status {
        case .connected: return "checkmark.shield.fill"
        case .disconnected: return "exclamationmark.triangle.fill"
        case .searching: return "antenna.radiowaves.left.and.right"
        case .bluetoothOff, .bluetoothUnauthorized, .bluetoothUnsupported: return "bolt.horizontal.circle"
        case .idle, .noDeviceSelected: return "applewatch"
        }
    }

    private var color: Color {
        switch status {
        case .connected: return .green
        case .disconnected: return .red
        case .searching: return .blue
        default: return .gray
        }
    }

    private var title: String {
        switch status {
        case .idle: return "準備中"
        case .bluetoothOff: return "Bluetooth がオフです"
        case .bluetoothUnauthorized: return "Bluetooth が許可されていません"
        case .bluetoothUnsupported: return "この端末は非対応です"
        case .noDeviceSelected: return "ウォッチを選んでください"
        case .searching: return "接続を待っています…"
        case .connected: return "見守り中"
        case .disconnected: return "接続が切れています"
        }
    }

    private var subtitle: String? {
        switch status {
        case .connected(let since):
            return "\(since.formatted(date: .omitted, time: .shortened)) から接続中"
        case .disconnected(let since):
            return "\(since.formatted(date: .omitted, time: .standard)) に切断（\(since.formatted(.relative(presentation: .named))))"
        case .searching:
            return "ウォッチが近くにあり、Garmin Connect と接続されているか確認してください"
        default:
            return nil
        }
    }
}

struct LatestEventRow: View {
    let event: LossEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let coordinate = event.coordinate {
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: coordinate, latitudinalMeters: 400, longitudinalMeters: 400)),
                    interactionModes: []) {
                    Marker(event.deviceName, systemImage: "applewatch", coordinate: coordinate)
                        .tint(.red)
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .allowsHitTesting(false)
            }
            Label(event.formattedDateTime, systemImage: "clock")
                .font(.subheadline)
            Label(event.placeDescription ?? "位置情報なし", systemImage: "mappin.and.ellipse")
                .font(.subheadline)
                .foregroundStyle(event.placeDescription == nil ? .secondary : .primary)
            if let back = event.reconnectedAt {
                Label("\(back.formatted(date: .omitted, time: .shortened)) に再接続", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 4)
    }
}
