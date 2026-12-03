//
//  NotificationManager.swift
//  GarminDisconnectNotify
//
//  置き忘れ通知の送信・取り消しと、通知タップ時の処理。
//

import Foundation
import UIKit
import UserNotifications

@MainActor
final class NotificationManager: NSObject, ObservableObject {
    static let shared = NotificationManager()

    static let lossCategory = "DEVICE_LOST"
    static let openMapsAction = "OPEN_MAPS"
    nonisolated private static let eventIDKey = "eventID"

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var timeSensitiveEnabled = true
    /// 通知タップで開くべき履歴（UI が監視してシートを出す）
    @Published var eventToOpen: UUID?

    private let center = UNUserNotificationCenter.current()

    func configure() {
        center.delegate = self
        let openMaps = UNNotificationAction(
            identifier: Self.openMapsAction,
            title: "マップで場所を開く",
            options: [.foreground])
        let category = UNNotificationCategory(
            identifier: Self.lossCategory,
            actions: [openMaps],
            intentIdentifiers: [],
            options: [])
        center.setNotificationCategories([category])
        Task { await refreshStatus() }
    }

    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        await refreshStatus()
    }

    func refreshStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        timeSensitiveEnabled = settings.timeSensitiveSetting != .disabled
    }

    // MARK: - 置き忘れ通知

    private func lossIdentifier(_ id: UUID) -> String { "loss-\(id.uuidString)" }

    /// 置き忘れ通知を出す。delay > 0 なら「その秒数後」に出す（再接続すれば取り消せる）。
    /// 同じ event に対して再度呼ぶと、内容と時刻が置き換わる。
    func scheduleLossAlert(for event: LossEvent, delay: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = "⌚️ \(event.deviceName) が離れました"
        content.body = event.notificationBody
        content.sound = .default
        content.categoryIdentifier = Self.lossCategory
        content.threadIdentifier = "loss"
        content.interruptionLevel = .timeSensitive   // 集中モード中でも届ける
        content.relevanceScore = 1.0
        content.userInfo = [Self.eventIDKey: event.id.uuidString]

        let trigger = delay >= 1
            ? UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            : nil
        center.add(UNNotificationRequest(
            identifier: lossIdentifier(event.id), content: content, trigger: trigger))
    }

    /// まだ出ていない置き忘れ通知を取り消す（待機時間内に再接続した場合）
    func cancelLossAlert(eventID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [lossIdentifier(eventID)])
    }

    func sendReconnected(for event: LossEvent) {
        let content = UNMutableNotificationContent()
        content.title = "✅ \(event.deviceName) と再接続しました"
        content.body = "置き忘れの心配はなくなりました。"
        content.threadIdentifier = "loss"
        content.interruptionLevel = .passive
        content.userInfo = [Self.eventIDKey: event.id.uuidString]
        // 置き忘れ通知は通知センターから消す
        center.removeDeliveredNotifications(withIdentifiers: [lossIdentifier(event.id)])
        center.add(UNNotificationRequest(
            identifier: "reconnect-\(event.id.uuidString)", content: content, trigger: nil))
    }

    /// 設定画面の「テスト通知」用
    func sendTest() {
        var sample = LossEvent(deviceName: "テストデバイス", disconnectedAt: Date())
        sample.address = "（テスト）現在地"
        sample.horizontalAccuracy = 10
        scheduleLossAlert(for: sample, delay: 0)
    }

    // MARK: - 通知タップ

    private func handle(eventID: UUID?, action: String) {
        guard let eventID else { return }
        if action == Self.openMapsAction,
           let url = EventStore.shared.event(id: eventID)?.mapsURL {
            UIApplication.shared.open(url)
        } else {
            eventToOpen = eventID
        }
    }
}

extension NotificationManager: UNUserNotificationCenterDelegate {
    /// アプリが前面にあってもバナー＋音を出す
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let idString = response.notification.request.content.userInfo[Self.eventIDKey] as? String
        let action = response.actionIdentifier
        await MainActor.run {
            self.handle(eventID: idString.flatMap(UUID.init(uuidString:)), action: action)
        }
    }
}
