# ファイル仕様
wnm-YYYY-MM-DD-種別。日付は書き込み日、時刻はオフセット付き ISO 8601。CSV は UTF-8 BOM、JSON Lines と状態 JSON は UTF-8。空欄は取得不可・初回・該当なし。列名はCSV先頭を参照。

|種別|行の意味|
|---|---|
|samples|採取開始 Timestamp、稼働時間、TCP 状態別・UDP 件数、DNSPid と所属プロセスのハンドル、キャッシュ件数、全プロセスのハンドル合計、CPU%、空き・監視メモリ。CollectionDurationMs は記録処理前まで。IntervalSeconds は開始間隔、ExpectedSeconds は目標、Missed は遅延からの欠測推定|
|ports|TCP4・TCP6・UDP4・UDP6 別の Start、End、Total、Excluded、ExcludedCount、Unique、Usage (%)、States の JSON|
|processes / owners-ID|上位和集合／初回異常の通信所有者全件。PID、起動時刻、状態、メモリ、DynamicLocalPorts はプロトコルとファミリーを含む番号数|
|checks|開始時刻、対象、種別、成否、LatencyMs、例外、経路。成功した ICMP は RTT、他は回収までの概算|
|adapters|NIC ごとの累積値、Delta 差分、BytesPerSecond、Physical、Changed。消失は Removed|
|events|TimeCreated、ProviderName、LogName、EventId、RecordId、Level、Message、Detected|
|alerts|検知時刻、Incident、Level、Reason、Occurred（既知の発生時刻）、New|
|detail-ID.jsonl|各行が独立した JSON。初回 Before と Settings、以降も Sample、TCP、UDP、Processes、Owners、Ports、Adapters、Checks、Events、Reasons を保存|
|app.jsonl|Timestamp、Source、Reason。保存不能時は警告へ切替|

runtime の events.json はチャンネル別カーソルと最近のキー、status.json は実行状態。監視中に変更しない。
