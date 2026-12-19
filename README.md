# Windows Network Monitor

Windows 11 Home / Pro で、通信が止まった時刻の前後を調べるローカル監視ツールです。イベント、ソケット、プロセス、NIC、疎通結果を照合します。原因の断定や自動修復は行いません。[合成レポート](docs/sample.html) はブラウザーで直接開けます。

## 初回起動
フォルダー一式を保持し、エクスプローラーでこの README があるフォルダーを開いてターミナルを起動します。Windows PowerShell 5.1 の標準機能のみ使用します。追加インストールは不要です。通常ユーザーで次の確認を行います。

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-Monitor.ps1 -Offline -Samples 2
Get-ChildItem "$env:LOCALAPPDATA\WindowsNetworkMonitor\logs"
~~~

約10秒以上かかります。外部試験を省き、ゲートウェイだけ疎通確認します。実行ポリシーの指定は子プロセス限りです。組織のポリシーがある場合はそれに従ってください。以降の例はスクリプトを実行できる PowerShell で使います。Restricted の場合は各コマンドの先頭にも同じ powershell.exe -NoProfile -ExecutionPolicy Bypass -File を付けます。

## 日常の操作

~~~powershell
.\Start-Monitor.ps1
# 手動実行の代わりに非表示で開始する場合
.\Start-Monitor.ps1 -Background
.\Get-Status.ps1
.\Stop-Monitor.ps1
.\Get-Status.ps1
~~~

手動実行中は別のターミナルから停止してください。Running が False になるまで現在の収集を待ちます。毎回ファイルを閉じて保存します。異常終了時も OS が排他を解放するため手動で再開できます。状態の Heartbeat は約1分ごとに更新されます。

既定の外部通信は30秒ごとに 1.1.1.1 と 8.8.8.8 への ICMP、example.com の名前解決と HTTPS GET です。無効化には -Offline または下記設定の External を false にします。監視データの送信はありません。

~~~powershell
Copy-Item .\config\config.example.json .\config\config.json
notepad.exe .\config\config.json
~~~

コピーは初回のみ。変更後は停止・再起動します。[全設定](docs/configuration.md) を参照してください。

## ログオン時起動と削除

~~~powershell
.\Install-Task.ps1
# 解除するとき
.\Stop-Monitor.ps1
.\Uninstall-Task.ps1
~~~

次回の現ユーザーのログオン時に非表示で起動し、ログオフで終了します。失敗終了は1分間隔で最大3回再試行します。同じ SID の登録を更新します。パスの移動後は再登録します。権限エラー時のみ同じアカウントで管理者実行を検討してください。削除時は停止確認と解除後にプログラムフォルダーを削除します。収集済みのデータは残ります。不要なら下記の専用フォルダーの内容を確認して別途削除します。

## 調査手順
データは %LOCALAPPDATA%\WindowsNetworkMonitor の logs、runtime、reports に保存されます。OneDrive 上にコードがあっても通常は記録を同期しません。

~~~powershell
.\Get-Report.ps1 -Date 2026-12-19
.\Get-Report.ps1 -StartDate 2026-12-18 -EndDate 2026-12-20
.\Get-Report.ps1 -Date 2026-12-19 -Mask
.\Export-MaskedLog.ps1 -Date 2026-12-19
~~~

出力された HTML をブラウザーで開きます。両端の日付を含みます。期間内のフィルターはブラウザーのローカル時刻です。長期間はファイルが大きくなるため、最初は障害当日を指定してください。

1. 欠測と app.jsonl の取得エラーを確認します。空欄は不明です。権限不足で TCP、UDP、DNS、アダプター、イベントが空欄の場合は [権限表](docs/security.md) を参照してください。
2. events.csv の発生時刻と alerts.csv の検知時刻を比較し、Incident と同じ ID の detail ファイルを探します。4231 は TCP、4266 は UDP。数十分後の件数が少なくても瞬間的な枯渇は否定できません。
3. ports の推定率と samples の Bound、TimeWait、CloseWait を比較します。TimeWait の急増は短命接続、CloseWait の持続は終了処理の遅延を調べる手がかりです。owners の PID と起動時刻を併用してください。Unknown を Idle に帰属させません。
4. DNS 1014、DNSHandles、疎通失敗と NIC 変化の順序を確認します。DNSHandles は共有 svchost 全体の値になり得ます。ICMP 単独の失敗やプロセスの順位だけでは原因を確定できません。

詳細ログには IP、プロセス名、イベント本文を含みます。未加工のファイルは共有しないでください。共有用 CSV は日時と選択した数値のみです。HTML の -Mask は自由記述等を非公開にします。匿名性は保証しません。

## 制約と開発
同期処理が長い場合、2秒の目標を超えます。実機の短期試験で通常時のメモリは最大209.8 MB、詳細時は285.54 MBでした。24時間連続運転は未確認です。[設計](docs/architecture.md)・[ログ仕様](docs/log-schema.md)・[トラブル対応](docs/troubleshooting.md)・[試験結果](docs/test-results.md) を参照してください。開発時のみ Pester 3.4 を使用し、Invoke-Pester .\tests と .\tests\Test-Static.ps1 を実行します。
