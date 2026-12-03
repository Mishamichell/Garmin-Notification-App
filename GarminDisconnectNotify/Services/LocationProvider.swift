//
//  LocationProvider.swift
//  GarminDisconnectNotify
//
//  切断した瞬間の iPhone の位置を取得し、住所に変換する。
//

import Foundation
import CoreLocation
import UIKit

@MainActor
final class LocationProvider: NSObject, ObservableObject {
    static let shared = LocationProvider()

    @Published private(set) var authorization: CLAuthorizationStatus
    @Published private(set) var accuracyAuthorization: CLAccuracyAuthorization

    private let manager: CLLocationManager
    private let geocoder = CLGeocoder()
    private var waiters: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        let manager = CLLocationManager()
        self.manager = manager
        authorization = manager.authorizationStatus
        accuracyAuthorization = manager.accuracyAuthorization
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var isAuthorized: Bool {
        authorization == .authorizedAlways || authorization == .authorizedWhenInUse
    }

    /// バックグラウンドで切断を検知したときにも位置を取るには「常に許可」が必要
    var canLocateInBackground: Bool { authorization == .authorizedAlways }

    /// 1回目: 「使用中のみ」→ 2回目: 「常に許可」へのアップグレードを依頼
    func requestPermission() {
        switch authorization {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            // 「常に許可」のダイアログは一度しか出せないので、2回目以降は設定アプリへ
            let askedKey = "location.askedAlways"
            if UserDefaults.standard.bool(forKey: askedKey) {
                openSettings()
            } else {
                UserDefaults.standard.set(true, forKey: askedKey)
                manager.requestAlwaysAuthorization()
            }
        case .denied, .restricted:
            openSettings()
        default:
            break
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    /// 「常に許可」のとき、大幅な位置変化の監視を開始する。
    /// 低電力で直近の位置をキャッシュでき、GPS が間に合わない場合のフォールバックになる。
    func startBackgroundSupport() {
        guard canLocateInBackground,
              CLLocationManager.significantLocationChangeMonitoringAvailable() else { return }
        manager.startMonitoringSignificantLocationChanges()
    }

    /// 現在地を取得する。timeout 以内に取れなければ最後に分かっている位置を返す。
    func currentLocation(timeout: TimeInterval) async -> CLLocation? {
        guard isAuthorized else { return nil }

        // 直近（10秒以内）かつ高精度なキャッシュがあれば即返す
        if let cached = manager.location,
           cached.timestamp.timeIntervalSinceNow > -10,
           cached.horizontalAccuracy >= 0, cached.horizontalAccuracy <= 50 {
            return cached
        }

        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if waiters.count == 1 {
                manager.requestLocation()
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard let self else { return }
                self.resolveWaiters(with: self.manager.location)
            }
        }
    }

    /// 住所文字列に変換する（timeout 秒で諦める）
    func address(for location: CLLocation, timeout: TimeInterval) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask { @MainActor in
                let placemarks = try? await self.geocoder.reverseGeocodeLocation(
                    location, preferredLocale: Locale(identifier: "ja_JP"))
                return placemarks?.first.flatMap(Self.format)
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            if first == nil { geocoder.cancelGeocode() }
            return first
        }
    }

    // MARK: - Private

    private func resolveWaiters(with location: CLLocation?) {
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume(returning: location) }
    }

    /// 「代々木公園（東京都渋谷区代々木神園町2）」のような表記を作る
    private static func format(_ p: CLPlacemark) -> String? {
        var parts: [String] = []
        for part in [p.administrativeArea, p.locality, p.subLocality, p.thoroughfare, p.subThoroughfare] {
            if let part, !part.isEmpty, !parts.contains(part) { parts.append(part) }
        }
        let isJapanese = (p.isoCountryCode ?? "JP") == "JP"
        let street = isJapanese ? parts.joined() : parts.reversed().joined(separator: ", ")
        let base = street.isEmpty ? p.name : street

        if let poi = p.areasOfInterest?.first, let base, !base.contains(poi) {
            return "\(poi)（\(base)）"
        }
        return base
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationProvider: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let accuracy = manager.accuracyAuthorization
        MainActor.assumeIsolated {
            self.authorization = status
            self.accuracyAuthorization = accuracy
            self.startBackgroundSupport()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let latest = locations.last
        MainActor.assumeIsolated {
            self.resolveWaiters(with: latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let fallback = manager.location
        MainActor.assumeIsolated {
            self.resolveWaiters(with: fallback)
        }
    }
}
