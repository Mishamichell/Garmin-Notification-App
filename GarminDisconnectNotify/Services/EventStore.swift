//
//  EventStore.swift
//  GarminDisconnectNotify
//
//  切断履歴を端末内（Application Support の JSON）に保存する。
//  位置情報は外部に送信しない。
//

import Foundation

@MainActor
final class EventStore: ObservableObject {
    static let shared = EventStore()

    /// 新しい順
    @Published private(set) var events: [LossEvent] = []

    private let maxEvents = 200
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.fileURL = dir.appendingPathComponent("loss-events.json")
        }
        load()
    }

    var latest: LossEvent? { events.first }

    func event(id: UUID) -> LossEvent? {
        events.first { $0.id == id }
    }

    func add(_ event: LossEvent) {
        events.insert(event, at: 0)
        if events.count > maxEvents { events.removeLast(events.count - maxEvents) }
        save()
    }

    func update(id: UUID, _ transform: (inout LossEvent) -> Void) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        transform(&events[index])
        save()
    }

    func remove(id: UUID) {
        events.removeAll { $0.id == id }
        save()
    }

    func remove(atOffsets offsets: IndexSet) {
        events.remove(atOffsets: offsets)
        save()
    }

    func removeAll() {
        events.removeAll()
        save()
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        events = (try? JSONDecoder().decode([LossEvent].self, from: data)) ?? []
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(events)
            // バックグラウンド（ロック中）でも書き込めるよう保護レベルを下げる
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            print("EventStore save failed:", error)
        }
    }
}
