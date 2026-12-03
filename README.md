# GarminDisconnectNotifyApp（置き忘れ防止）

⌚️🔔 **Garmin ウォッチとの Bluetooth 接続が切れた瞬間に、離れた「時刻」と「場所」を iPhone に通知する iOS アプリ**

![アプリアイコン](GarminDisconnectNotify/Assets.xcassets/AppIcon.appiconset/Icon-83.5pt@2x.png)

---

## ✨ 主な機能

| 機能 | 内容 |
| --- | --- |
| 即時通知 | 接続が切れた瞬間に通知（Time Sensitive 通知で集中モード中も届く） |
| 時刻と場所 | 「14:32:05 に切断 📍 東京都渋谷区神南1丁目 付近（±15m）」のように通知 |
| 地図で確認 | 通知をタップすると地図で表示。「マップで場所を開く」で徒歩経路も |
| 誤検知防止 | 「10秒 / 30秒 / 1分 待つ」を選ぶと、その間に再接続すれば通知しない |
| 再接続通知 | ウォッチが戻ってきたら知らせ、置き忘れ通知を消す |
| 履歴 | 過去の切断の時刻・場所を一覧／地図で確認、共有 |
| デバイス選択 | 接続中の Garmin を自動で一覧表示（機種名のハードコードを廃止） |
| 常時監視 | BLE State Restoration で、アプリが裏で終了されても iOS が再起動して監視を継続 |

## 🧠 仕組み

```
Garmin Connect と接続中のウォッチ
        │ retrieveConnectedPeripherals / retrievePeripherals(withIdentifiers:)
        ▼
DeviceMonitor ── connect()（iOS ではタイムアウトしない＝ずっと見守る）
        │ didDisconnectPeripheral
        ▼
切断時刻を記録 → LocationProvider で現在地＋住所を取得（最大 約8秒）
        ▼
NotificationManager で通知（待ち時間ありなら予約 → 再接続で取り消し）
        ▼
connect() を再発行 → 戻ってきたら didConnect で「再接続」
```

- 場所は **切断した瞬間の iPhone の位置** です（BLE の届く範囲 ≒ 10〜30m 以内にウォッチがある可能性が高い）。
- 時刻は **記録した場所の現地時間のまま** 表示します（海外で記録した履歴を日本で見ても日本時間に変換しません。端末と違うタイムゾーンの記録には「(GMT+1)」などを添えます）。
- 位置情報・履歴は端末内（Application Support）にのみ保存し、外部送信しません。

## 📂 構成

```
GarminDisconnectNotify/
├─ GarminDisconnectNotifyApp.swift   # AppDelegate で起動時に監視開始（State Restoration 対応）
├─ ContentView.swift                 # オンボーディング / ホーム切替、通知タップで詳細表示
├─ Models/  LossEvent.swift, AppSettings.swift
├─ Services/ DeviceMonitor.swift, LocationProvider.swift, NotificationManager.swift, EventStore.swift
└─ Views/   OnboardingView, HomeView, DevicePickerView, HistoryView, EventDetailView, SettingsView
```

## 🛠 環境

- Xcode 16 以上 / iOS 17 以降（**実機必須**。シミュレータは Bluetooth 非対応）
- Garmin ウォッチ（Garmin Connect アプリでペアリング済み）

## ⚙️ セットアップ

1. リポジトリをクローンして `GarminDisconnectNotify.xcodeproj` を開く
2. Signing & Capabilities で自分の Team を選択（Time Sensitive Notifications が自動で有効になります）
3. 実機で実行 → 通知・Bluetooth・位置情報（常に許可）を許可 → ウォッチを選択

### 動作確認のコツ

- ウォッチを置いたまま iPhone を持って離れる、またはウォッチの Bluetooth（スマートフォン接続）をオフにする
- 設定画面の「テスト通知を送る」で通知の見た目を確認できます

## 🚀 App Store リリース前チェックリスト

- [ ] **アプリ名に「Garmin」を含めない**（商標のためリジェクト対象になりやすい。表示名は「置き忘れ防止」に設定済み。説明文での「Garmin ウォッチに対応」程度の記載は可）
- [ ] Bundle ID・Team を自分のものに変更
- [ ] App Store Connect の「App のプライバシー」: データ収集なし（位置情報は端末外に送信しない）
- [ ] 審査メモに「Bluetooth と位置情報（常に許可）をバックグラウンドで使う理由」と動作確認手順を記載
- [ ] プライバシーポリシー URL を用意
- [ ] スクリーンショット（6.9 / 6.5 インチ）

## ⚠️ 制限事項

- App スイッチャーでアプリを上スワイプして終了すると、iOS の仕様で監視が止まります（再度起動すれば再開）
- iPhone の Bluetooth をオフにした場合は「置き忘れ」とはみなさず通知しません
- 位置情報が「使用中のみ」の場合、画面を閉じているときは場所を記録できません
