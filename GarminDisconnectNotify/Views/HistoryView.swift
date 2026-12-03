//
//  HistoryView.swift
//  GarminDisconnectNotify
//

import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: EventStore
    @State private var confirmClear = false

    var body: some View {
        List {
            ForEach(store.events) { event in
                NavigationLink {
                    EventDetailView(eventID: event.id)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(event.formattedDateTime).font(.headline)
                            Spacer()
                            if event.reconnectedAt != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }
                        Text(event.placeDescription ?? "位置情報なし")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Text(event.deviceName)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .onDelete { store.remove(atOffsets: $0) }
        }
        .overlay {
            if store.events.isEmpty {
                ContentUnavailableView("履歴はありません",
                                       systemImage: "clock",
                                       description: Text("ウォッチとの接続が切れると、ここに時刻と場所が記録されます。"))
            }
        }
        .navigationTitle("履歴")
        .toolbar {
            if !store.events.isEmpty {
                Button("すべて削除", role: .destructive) { confirmClear = true }
            }
        }
        .confirmationDialog("履歴をすべて削除しますか？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("すべて削除", role: .destructive) { store.removeAll() }
        }
    }
}
