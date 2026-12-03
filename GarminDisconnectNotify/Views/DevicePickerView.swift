//
//  DevicePickerView.swift
//  GarminDisconnectNotify
//

import SwiftUI

struct DevicePickerView: View {
    @EnvironmentObject private var monitor: DeviceMonitor
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false

    /// 選択後に呼ばれる（オンボーディング完了などに使う）
    var onSelected: (() -> Void)? = nil

    private var visible: [DeviceMonitor.Candidate] {
        showAll ? monitor.candidates : monitor.candidates.filter(\.isLikelyGarmin)
    }

    var body: some View {
        List {
            Section {
                ForEach(visible) { candidate in
                    Button {
                        monitor.select(candidate)
                        monitor.stopScan()
                        onSelected?()
                        dismiss()
                    } label: {
                        CandidateRow(candidate: candidate,
                                     isSelected: candidate.id == monitor.selectedDeviceID)
                    }
                    .foregroundStyle(.primary)
                }
                if visible.isEmpty {
                    ContentUnavailableView {
                        Label(monitor.isScanning ? "探しています…" : "見つかりません",
                              systemImage: "applewatch.radiowaves.left.and.right")
                    } description: {
                        Text("ウォッチを iPhone の近くに置き、Garmin Connect アプリで接続済みになっているか確認してください。")
                    }
                }
            } header: {
                HStack {
                    Text("近くのウォッチ")
                    if monitor.isScanning { ProgressView().padding(.leading, 4) }
                }
            }

            Section {
                Toggle("Garmin 以外のデバイスも表示", isOn: $showAll)
            } footer: {
                Text("一覧に出ない場合は「Garmin 以外のデバイスも表示」をオンにするか、再検索してください。")
            }

            if monitor.selectedDeviceID != nil {
                Section {
                    Button("監視を解除", role: .destructive) {
                        monitor.forgetDevice()
                    }
                }
            }
        }
        .navigationTitle("ウォッチを選ぶ")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("再検索") { monitor.startScan() }
                    .disabled(monitor.isScanning)
            }
        }
        .onAppear { monitor.start(); monitor.startScan() }
        .onChange(of: monitor.status) { _, _ in
            // Bluetooth 許可直後にスキャンを開始する
            if !monitor.isScanning, monitor.candidates.isEmpty { monitor.startScan() }
        }
        .onDisappear { monitor.stopScan() }
    }
}

private struct CandidateRow: View {
    let candidate: DeviceMonitor.Candidate
    let isSelected: Bool

    var body: some View {
        HStack {
            Image(systemName: candidate.isLikelyGarmin ? "applewatch" : "dot.radiowaves.left.and.right")
                .frame(width: 28)
                .foregroundStyle(.tint)
            VStack(alignment: .leading) {
                Text(candidate.name).font(.body)
                Text(candidate.isConnected ? "iPhone と接続中" : signalText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark").foregroundStyle(.tint)
            }
        }
    }

    private var signalText: String {
        guard let rssi = candidate.rssi else { return "近くにあります" }
        switch rssi {
        case (-60)...: return "とても近い"
        case (-75)...: return "近い"
        default: return "やや遠い"
        }
    }
}
