# トラブル対応
- 起動直後に終了する場合は手動で起動し、JSON、排他、実行ポリシー、専用フォルダーの再解析ポイントを確認する。
- Running が True のまま停止しない場合は Heartbeat と採取時間を確認する。PID だけで強制終了しない。
- app の Storage limit は MaxMB または ReserveMB に到達した状態。空き容量を確保し、設定変更時は再起動する。書き込み不能時は手動起動の警告も確認する。
- Missing counters は統計のない NIC。ゼロエラーと解釈しない。ポート情報が空の場合は netsh interface ipv4 show dynamicport tcp の出力を確認する。
- レポートの不正行は元 CSV を保全して確認する。壊れた行の完全復元は行わない。イベントカーソル破損時は直近履歴から再開する。
- 復帰後は IntervalSeconds と Missed を確認する。スリープ中のサンプルは埋めない。
