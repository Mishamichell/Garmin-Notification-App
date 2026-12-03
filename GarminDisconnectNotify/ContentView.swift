//
//  ContentView.swift
//  GarminDisconnectNotify
//
//  Created by proken_2025a_map on 2025/07/26.
//

import SwiftUI

struct ContentView: View {
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @EnvironmentObject private var notifications: NotificationManager
    @EnvironmentObject private var store: EventStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if onboardingDone {
                HomeView()
            } else {
                OnboardingView()
            }
        }
        // 通知をタップしたらその履歴の地図を開く
        .sheet(item: Binding(
            get: { notifications.eventToOpen.flatMap { store.event(id: $0) } },
            set: { if $0 == nil { notifications.eventToOpen = nil } }
        )) { event in
            NavigationStack {
                EventDetailView(eventID: event.id)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("閉じる") { notifications.eventToOpen = nil }
                        }
                    }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await notifications.refreshStatus() }
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(DeviceMonitor.shared)
        .environmentObject(EventStore.shared)
        .environmentObject(LocationProvider.shared)
        .environmentObject(NotificationManager.shared)
}
