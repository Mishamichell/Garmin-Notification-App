//
//  LossEvent.swift
//  GarminDisconnectNotify
//
//  ウォッチとの接続が切れた（＝置き忘れた可能性がある）1回分の記録。
//

import Foundation
import CoreLocation

struct LossEvent: Identifiable, Codable, Hashable {
    let id: UUID
    let deviceName: String
    /// 接続が切れた時刻
    let disconnectedAt: Date

    // 切断時の iPhone の位置（＝ウォッチを置いてきた場所の目安）
    var latitude: Double?
    var longitude: Double?
    var horizontalAccuracy: Double?
    var locationTimestamp: Date?
    /// 逆ジオコーディングした住所（取得できなかった場合は nil）
    var address: String?

    /// 再接続できた時刻（まだ戻っていなければ nil）
    var reconnectedAt: Date?

    /// 記録した場所のタイムゾーン。表示は常にこの現地時間で行い、
    /// 後から別のタイムゾーン（日本など）で見ても変換しない。
    /// 旧バージョンの記録には無いので Optional。
    var timeZoneIdentifier: String?

    init(id: UUID = UUID(), deviceName: String, disconnectedAt: Date,
         timeZone: TimeZone = .current) {
        self.id = id
        self.deviceName = deviceName
        self.disconnectedAt = disconnectedAt
        self.timeZoneIdentifier = timeZone.identifier
    }

    /// 記録時のタイムゾーン（不明な場合のみ端末の現在のタイムゾーン）
    var timeZone: TimeZone {
        timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .current
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    mutating func apply(location: CLLocation) {
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        horizontalAccuracy = location.horizontalAccuracy
        locationTimestamp = location.timestamp
    }

    /// Apple マップで開く URL（ピン＋徒歩経路）
    var mapsURL: URL? {
        guard let coordinate else { return nil }
        var components = URLComponents(string: "https://maps.apple.com/")
        let ll = "\(coordinate.latitude),\(coordinate.longitude)"
        components?.queryItems = [
            URLQueryItem(name: "ll", value: ll),
            URLQueryItem(name: "daddr", value: ll),
            URLQueryItem(name: "dirflg", value: "w"),
            URLQueryItem(name: "q", value: "\(deviceName) を置いた場所"),
        ]
        return components?.url
    }
}

// MARK: - 表示用テキスト

extension LossEvent {
    private static var formatterCache: [String: DateFormatter] = [:]

    /// 記録時のタイムゾーンで固定したフォーマッタ
    private func formatter(_ pattern: String) -> DateFormatter {
        let key = "\(pattern)|\(timeZone.identifier)"
        if let cached = Self.formatterCache[key] { return cached }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.timeZone = timeZone
        f.dateFormat = pattern
        Self.formatterCache[key] = f
        return f
    }

    /// 端末の現在のタイムゾーンと違う場合だけ「(GMT+1)」のように添える
    private var zoneSuffix: String {
        guard timeZone.secondsFromGMT(for: disconnectedAt) != TimeZone.current.secondsFromGMT(for: disconnectedAt)
        else { return "" }
        let abbr = timeZone.abbreviation(for: disconnectedAt) ?? timeZone.identifier
        return " (\(abbr))"
    }

    private func isSameLocalDayAsNow(_ date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.isDate(date, inSameDayAs: Date())
    }

    /// 記録時の現地時間で「H:mm:ss」または「M月d日(E) H:mm:ss」
    func localTime(_ date: Date) -> String {
        let pattern = isSameLocalDayAsNow(date) ? "H:mm:ss" : "M月d日(E) H:mm:ss"
        return formatter(pattern).string(from: date) + zoneSuffix
    }

    /// 記録時の現地時間で「M月d日(E) H:mm:ss」
    func localDateTime(_ date: Date) -> String {
        formatter("M月d日(E) H:mm:ss").string(from: date) + zoneSuffix
    }

    var formattedTime: String { localTime(disconnectedAt) }

    var formattedDateTime: String { localDateTime(disconnectedAt) }

    /// 「東京都渋谷区神南1丁目 付近（±15m）」のような場所の説明
    var placeDescription: String? {
        if let address {
            if let acc = horizontalAccuracy, acc > 0 {
                return "\(address) 付近（±\(Int(acc.rounded()))m）"
            }
            return "\(address) 付近"
        }
        if let coordinate {
            return String(format: "緯度 %.5f, 経度 %.5f 付近", coordinate.latitude, coordinate.longitude)
        }
        return nil
    }

    /// 通知本文
    var notificationBody: String {
        var lines = ["\(formattedTime) に \(deviceName) との接続が切れました。"]
        if let place = placeDescription {
            lines.append("📍 \(place)")
        } else {
            lines.append("📍 位置情報を取得できませんでした")
        }
        return lines.joined(separator: "\n")
    }
}
