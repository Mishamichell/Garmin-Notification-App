//
//  EventDetailView.swift
//  GarminDisconnectNotify
//

import SwiftUI
import MapKit

struct EventDetailView: View {
    let eventID: UUID
    @EnvironmentObject private var store: EventStore

    var body: some View {
        if let event = store.event(id: eventID) {
            content(for: event)
        } else {
            ContentUnavailableView("記録が見つかりません", systemImage: "questionmark.circle")
        }
    }

    private func content(for event: LossEvent) -> some View {
        List {
            if let coordinate = event.coordinate {
                Section {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coordinate, latitudinalMeters: 300, longitudinalMeters: 300))) {
                        if let acc = event.horizontalAccuracy, acc > 0 {
                            MapCircle(center: coordinate, radius: acc)
                                .foregroundStyle(.red.opacity(0.15))
                                .stroke(.red.opacity(0.6), lineWidth: 1)
                        }
                        Marker(event.deviceName, systemImage: "applewatch", coordinate: coordinate)
                            .tint(.red)
                        UserAnnotation()
                    }
                    .mapControls {
                        MapUserLocationButton()
                        MapCompass()
                    }
                    .frame(height: 320)
                    .listRowInsets(EdgeInsets())
                }
            }

            Section("記録") {
                LabeledContent("デバイス", value: event.deviceName)
                LabeledContent("離れた時刻", value: event.formattedDateTime)
                LabeledContent("タイムゾーン", value: event.timeZone.localizedName(for: .standard, locale: Locale(identifier: "ja_JP")) ?? event.timeZone.identifier)
                if let back = event.reconnectedAt {
                    LabeledContent("再接続した時刻", value: event.localDateTime(back))
                } else {
                    LabeledContent("再接続", value: "まだ")
                }
            }

            Section("場所") {
                if let address = event.address {
                    LabeledContent("住所", value: address)
                }
                if let coordinate = event.coordinate {
                    LabeledContent("座標", value: String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude))
                    if let acc = event.horizontalAccuracy, acc > 0 {
                        LabeledContent("精度", value: "±\(Int(acc.rounded()))m")
                    }
                } else {
                    Text("この記録には位置情報がありません。位置情報を「常に許可」にすると記録されます。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if let url = event.mapsURL {
                Section {
                    Link(destination: url) {
                        Label("マップで徒歩経路を表示", systemImage: "figure.walk")
                    }
                    ShareLink(item: url, subject: Text("ウォッチを置いた場所"),
                              message: Text(event.notificationBody)) {
                        Label("場所を共有", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("位置は接続が切れた瞬間の iPhone の場所です。Bluetooth の届く範囲（約10〜30m）にウォッチがある可能性が高いです。")
                }
            }
        }
        .navigationTitle(event.formattedTime)
        .navigationBarTitleDisplayMode(.inline)
    }
}
