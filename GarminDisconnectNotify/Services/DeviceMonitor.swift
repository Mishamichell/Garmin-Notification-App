//
//  DeviceMonitor.swift
//  GarminDisconnectNotify
//
//  選択したウォッチとの BLE 接続を監視し、切れたら時刻と場所つきで通知する。
//
//  仕組み:
//  - Garmin は Garmin Connect と接続中はアドバタイズしないため、スキャンではなく
//    retrieveConnectedPeripherals / retrievePeripherals(withIdentifiers:) で取得する。
//  - iOS の connect() はタイムアウトしないので、切断後すぐ connect() を投げておけば
//    「戻ってきた（再接続）」も検知できる。
//  - State Restoration により、アプリがメモリから破棄されても切断時に iOS が再起動してくれる。
//

import Foundation
import CoreBluetooth
import UIKit

@MainActor
final class DeviceMonitor: NSObject, ObservableObject {
    static let shared = DeviceMonitor()

    enum Status: Equatable {
        case idle                       // まだ Bluetooth を開始していない
        case bluetoothOff
        case bluetoothUnauthorized
        case bluetoothUnsupported
        case noDeviceSelected
        case searching                  // 選択済みだが未接続（初回）
        case connected(since: Date)
        case disconnected(since: Date)  // 置き忘れ中
    }

    struct Candidate: Identifiable, Equatable {
        let id: UUID
        var name: String
        var rssi: Int?
        var isConnected: Bool
        var isLikelyGarmin: Bool
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var candidates: [Candidate] = []
    @Published private(set) var isScanning = false
    @Published private(set) var selectedDeviceName: String?

    private var central: CBCentralManager?
    private var target: CBPeripheral?
    private var discovered: [UUID: CBPeripheral] = [:]
    private var intentionalDisconnects: Set<UUID> = []
    private var lossTask: Task<Void, Never>?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var scanStopTask: Task<Void, Never>?

    private let defaults = UserDefaults.standard
    private let restoreIdentifier = "GarminDisconnectNotify.central"

    override init() {
        super.init()
        selectedDeviceName = defaults.string(forKey: SettingsKey.deviceName)
    }

    var selectedDeviceID: UUID? {
        defaults.string(forKey: SettingsKey.deviceID).flatMap(UUID.init(uuidString:))
    }

    /// 置き忘れ中のイベント（アプリが再起動されても引き継ぐ）
    private var openLossEventID: UUID? {
        get { defaults.string(forKey: SettingsKey.openLossEventID).flatMap(UUID.init(uuidString:)) }
        set { defaults.set(newValue?.uuidString, forKey: SettingsKey.openLossEventID) }
    }

    // MARK: - Public API

    /// CBCentralManager を生成する（初回は Bluetooth 許可ダイアログが出る）
    func start() {
        guard central == nil else { return }
        central = CBCentralManager(
            delegate: self,
            queue: nil,
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: restoreIdentifier,
                CBCentralManagerOptionShowPowerAlertKey: true,
            ])
    }

    /// デバイス選択画面用：接続中のデバイス＋周辺のデバイスを探す
    func startScan() {
        guard let central, central.state == .poweredOn else { return }
        refreshConnectedCandidates()
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true

        scanStopTask?.cancel()
        scanStopTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled else { return }
            self?.stopScan()
        }
    }

    func stopScan() {
        scanStopTask?.cancel()
        central?.stopScan()
        isScanning = false
    }

    func select(_ candidate: Candidate) {
        guard let central else { return }
        if let old = target, old.identifier != candidate.id {
            intentionalDisconnects.insert(old.identifier)
            central.cancelPeripheralConnection(old)
        }
        defaults.set(candidate.id.uuidString, forKey: SettingsKey.deviceID)
        defaults.set(candidate.name, forKey: SettingsKey.deviceName)
        selectedDeviceName = candidate.name
        openLossEventID = nil
        target = discovered[candidate.id]
        status = .searching
        connectTarget()
    }

    func forgetDevice() {
        if let target, let central {
            intentionalDisconnects.insert(target.identifier)
            central.cancelPeripheralConnection(target)
        }
        target = nil
        defaults.removeObject(forKey: SettingsKey.deviceID)
        defaults.removeObject(forKey: SettingsKey.deviceName)
        selectedDeviceName = nil
        openLossEventID = nil
        status = .noDeviceSelected
    }

    // MARK: - Connection

    private func connectTarget() {
        guard let central, central.state == .poweredOn else { return }
        guard let id = selectedDeviceID else {
            status = .noDeviceSelected
            return
        }
        if target?.identifier != id {
            target = central.retrievePeripherals(withIdentifiers: [id]).first
        }
        guard let target else {
            status = .searching
            return
        }
        if target.state == .connected {
            markConnected()
        } else if case .disconnected = status {
            // 置き忘れ中の表示は維持
        } else {
            status = .searching
        }
        // 既に接続済みでも connect() を呼ぶと、このアプリとしての接続が確立され
        // 切断イベントを受け取れるようになる。
        central.connect(target, options: nil)
    }

    private func refreshConnectedCandidates() {
        guard let central else { return }
        let connected = central.retrieveConnectedPeripherals(withServices: GarminBLE.serviceUUIDs)
        for p in connected {
            discovered[p.identifier] = p
            upsertCandidate(id: p.identifier, name: p.name, rssi: nil, isConnected: true)
        }
    }

    private func upsertCandidate(id: UUID, name: String?, rssi: Int?, isConnected: Bool) {
        guard let name, !name.isEmpty else { return }
        if let i = candidates.firstIndex(where: { $0.id == id }) {
            candidates[i].name = name
            if let rssi { candidates[i].rssi = rssi }
            candidates[i].isConnected = candidates[i].isConnected || isConnected
        } else {
            candidates.append(Candidate(id: id, name: name, rssi: rssi,
                                        isConnected: isConnected,
                                        isLikelyGarmin: GarminBLE.isLikelyGarmin(name: name)))
        }
        candidates.sort {
            if $0.isLikelyGarmin != $1.isLikelyGarmin { return $0.isLikelyGarmin }
            if $0.isConnected != $1.isConnected { return $0.isConnected }
            return ($0.rssi ?? -999) > ($1.rssi ?? -999)
        }
    }

    // MARK: - Loss / Recovery

    private func markConnected() {
        if case .connected = status { return }
        status = .connected(since: Date())
    }

    private func handleLoss(of peripheral: CBPeripheral) {
        let now = Date()
        status = .disconnected(since: now)

        let name = selectedDeviceName ?? peripheral.name ?? "ウォッチ"
        let event = LossEvent(deviceName: name, disconnectedAt: now)
        EventStore.shared.add(event)
        openLossEventID = event.id

        let grace = AppSettings.graceSeconds
        beginBackgroundTask()

        // 待ち時間がある場合は、まず時刻だけの通知を予約しておく（途中でアプリが止まっても必ず届く）
        if grace > 0 {
            NotificationManager.shared.scheduleLossAlert(for: event, delay: grace)
        }

        lossTask?.cancel()
        lossTask = Task { [weak self] in
            let location = await LocationProvider.shared.currentLocation(timeout: 5)
            var address: String?
            if let location {
                address = await LocationProvider.shared.address(for: location, timeout: 3)
            }

            // 待ち時間内に再接続していたら何もしない
            guard !Task.isCancelled,
                  let self, self.openLossEventID == event.id else {
                self?.endBackgroundTask()
                return
            }

            EventStore.shared.update(id: event.id) {
                if let location { $0.apply(location: location) }
                $0.address = address
            }
            let enriched = EventStore.shared.event(id: event.id) ?? event

            if grace > 0 {
                let remaining = grace - Date().timeIntervalSince(now)
                if remaining > 0 {
                    // 予約済み通知を位置情報入りに差し替え
                    NotificationManager.shared.scheduleLossAlert(for: enriched, delay: max(1, remaining))
                }
            } else {
                NotificationManager.shared.scheduleLossAlert(for: enriched, delay: 0)
            }
            self.endBackgroundTask()
        }
    }

    private func handleRecovery() {
        markConnected()
        guard let eventID = openLossEventID else { return }
        openLossEventID = nil

        guard let event = EventStore.shared.event(id: eventID) else { return }
        let elapsed = Date().timeIntervalSince(event.disconnectedAt)

        if elapsed < AppSettings.graceSeconds {
            // 一瞬の切断（誤検知）とみなして通知も履歴も取り消す
            lossTask?.cancel()
            NotificationManager.shared.cancelLossAlert(eventID: eventID)
            EventStore.shared.remove(id: eventID)
        } else {
            EventStore.shared.update(id: eventID) { $0.reconnectedAt = Date() }
            if AppSettings.notifyOnReconnect {
                NotificationManager.shared.sendReconnected(for: event)
            }
        }
    }

    private func beginBackgroundTask() {
        endBackgroundTask()
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "LossAlert") { [weak self] in
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

// MARK: - CBCentralManagerDelegate

extension DeviceMonitor: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        MainActor.assumeIsolated {
            switch state {
            case .poweredOn:
                if self.selectedDeviceID == nil {
                    self.status = .noDeviceSelected
                } else {
                    self.connectTarget()
                }
            case .poweredOff, .resetting:
                self.status = .bluetoothOff
            case .unauthorized:
                self.status = .bluetoothUnauthorized
            case .unsupported:
                self.status = .bluetoothUnsupported
            default:
                break
            }
        }
    }

    /// アプリが破棄された後、BLE イベントで iOS に再起動されたときに呼ばれる
    nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        MainActor.assumeIsolated {
            guard let id = self.selectedDeviceID,
                  let restored = peripherals.first(where: { $0.identifier == id }) else { return }
            self.target = restored
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any],
                                    rssi RSSI: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        let rssi = RSSI.intValue
        MainActor.assumeIsolated {
            self.discovered[peripheral.identifier] = peripheral
            self.upsertCandidate(id: peripheral.identifier, name: name,
                                 rssi: rssi == 127 ? nil : rssi, isConnected: false)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            guard peripheral.identifier == self.selectedDeviceID else { return }
            self.target = peripheral
            self.handleRecovery()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didFailToConnect peripheral: CBPeripheral,
                                    error: Error?) {
        MainActor.assumeIsolated {
            guard peripheral.identifier == self.selectedDeviceID else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                self?.connectTarget()
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        let state = central.state
        MainActor.assumeIsolated {
            let id = peripheral.identifier
            if self.intentionalDisconnects.remove(id) != nil { return }
            guard id == self.selectedDeviceID else { return }

            // Bluetooth を自分でオフにした場合は置き忘れではない
            guard state == .poweredOn else {
                self.status = .bluetoothOff
                return
            }

            self.handleLoss(of: peripheral)
            // 戻ってきたら didConnect が呼ばれる（connect はタイムアウトしない）
            central.connect(peripheral, options: nil)
        }
    }
}

// MARK: - Garmin 判定

enum GarminBLE {
    /// 接続中のデバイスを取得するためのサービス UUID 候補
    static let serviceUUIDs: [CBUUID] = [
        CBUUID(string: "6A4E2401-667B-11E3-949A-0800200C9A66"), // Garmin GFDI (v1)
        CBUUID(string: "6A4E2800-667B-11E3-949A-0800200C9A66"), // Garmin Multi-Link GFDI (v2)
        CBUUID(string: "6A4E2500-667B-11E3-949A-0800200C9A66"),
        CBUUID(string: "FE1F"),  // Garmin International
        CBUUID(string: "180D"),  // Heart Rate（心拍ブロードキャスト時）
        CBUUID(string: "180A"),  // Device Information
    ]

    private static let keywords = [
        "garmin", "forerunner", "fenix", "fēnix", "epix", "venu", "vivo", "instinct",
        "enduro", "edge", "approach", "descent", "marq", "quatix", "tactix", "lily",
        "bounce", "swim", "hrm", "index", "d2 ",
    ]

    static func isLikelyGarmin(name: String) -> Bool {
        let lower = name.lowercased()
        return keywords.contains { lower.contains($0) }
    }
}
