//
//  GarminDisconnectNotifyTests.swift
//  GarminDisconnectNotifyTests
//

import Foundation
import CoreLocation
import Testing
@testable import GarminDisconnectNotify

struct LossEventTests {

    @Test func bodyIncludesTimeAndAddress() {
        var event = LossEvent(deviceName: "Forerunner 255S", disconnectedAt: Date())
        event.address = "東京都渋谷区神南1丁目"
        event.horizontalAccuracy = 14.6

        let body = event.notificationBody
        #expect(body.contains("Forerunner 255S"))
        #expect(body.contains(event.formattedTime))
        #expect(body.contains("東京都渋谷区神南1丁目 付近（±15m）"))
    }

    @Test func bodyFallsBackToCoordinates() {
        var event = LossEvent(deviceName: "fenix 7", disconnectedAt: Date())
        event.apply(location: CLLocation(latitude: 35.681236, longitude: 139.767125))
        #expect(event.placeDescription?.contains("35.68124") == true)
        #expect(event.mapsURL?.host == "maps.apple.com")
    }

    @Test func bodyWithoutLocation() {
        let event = LossEvent(deviceName: "Venu 3", disconnectedAt: Date())
        #expect(event.placeDescription == nil)
        #expect(event.mapsURL == nil)
        #expect(event.notificationBody.contains("位置情報を取得できませんでした"))
    }

    @Test func keepsLocalTimeOfRecordingPlace() throws {
        // 2026-07-01 12:00:00 UTC にロンドン（夏時間 UTC+1）で記録 → 13:00:00 と表示されるべき
        let date = Date(timeIntervalSince1970: 1_782_907_200)
        let london = try #require(TimeZone(identifier: "Europe/London"))
        let event = LossEvent(deviceName: "fenix 7", disconnectedAt: date, timeZone: london)

        #expect(event.formattedDateTime.hasPrefix("7月1日(水) 13:00:00"))

        // 保存→読み込み後も現地時間のまま
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(LossEvent.self, from: data)
        #expect(decoded.timeZoneIdentifier == "Europe/London")
        #expect(decoded.formattedDateTime == event.formattedDateTime)
    }

    @Test func oldRecordsWithoutTimeZoneStillDecode() throws {
        let json = #"{"id":"\#(UUID().uuidString)","deviceName":"Venu","disconnectedAt":0}"#
        let decoded = try JSONDecoder().decode(LossEvent.self, from: Data(json.utf8))
        #expect(decoded.timeZoneIdentifier == nil)
        #expect(decoded.timeZone == .current)
    }

    @Test func garminNameDetection() {
        #expect(GarminBLE.isLikelyGarmin(name: "Forerunner 255S Music"))
        #expect(GarminBLE.isLikelyGarmin(name: "fēnix 8"))
        #expect(!GarminBLE.isLikelyGarmin(name: "AirPods Pro"))
    }
}

@MainActor
struct EventStoreTests {

    private func makeStore() -> (EventStore, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("events-\(UUID().uuidString).json")
        return (EventStore(fileURL: url), url)
    }

    @Test func addUpdatePersist() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let event = LossEvent(deviceName: "Instinct 2", disconnectedAt: Date())
        store.add(event)
        store.update(id: event.id) { $0.address = "大阪府大阪市北区" }

        let reloaded = EventStore(fileURL: url)
        #expect(reloaded.latest?.id == event.id)
        #expect(reloaded.latest?.address == "大阪府大阪市北区")
    }

    @Test func newestFirstAndRemove() {
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let a = LossEvent(deviceName: "A", disconnectedAt: Date(timeIntervalSinceNow: -60))
        let b = LossEvent(deviceName: "B", disconnectedAt: Date())
        store.add(a)
        store.add(b)
        #expect(store.events.map(\.deviceName) == ["B", "A"])

        store.remove(id: b.id)
        #expect(store.latest?.id == a.id)
    }
}
