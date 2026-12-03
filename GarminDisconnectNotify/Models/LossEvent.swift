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

    init(id: UUID = UUID(), deviceName: String, disconnectedAt: Date) {
        self.id = id
        self.deviceName = deviceName
        self.disconnectedAt = disconnectedAt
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
    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "H:mm:ss"
        return f
    }()

    static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日(E) H:mm:ss"
        return f
    }()

    var formattedTime: String {
        Calendar.current.isDateInToday(disconnectedAt)
            ? Self.timeFormatter.string(from: disconnectedAt)
            : Self.dateTimeFormatter.string(from: disconnectedAt)
    }

    var formattedDateTime: String { Self.dateTimeFormatter.string(from: disconnectedAt) }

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
