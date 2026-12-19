# 起動時設定
config/config.example.json が既定値。全体を config/config.json にコピーして変更する。部分上書き不可。整数は正数。時間は Seconds、タイムアウトのみ ms。空き容量と上限は 1 MB = 1048576 bytes。

|キー|既定値・意味|
|---|---|
|SampleSeconds / ProbeSeconds / EventSeconds|通常10、疎通30、イベント照合2|
|TimeoutMs / External|3000（最大30000）、true。false でゲートウェイだけ|
|HistorySeconds / BurstSeconds / FastSeconds|前300（最大3600）、後60、詳細間隔2。Fast は通常以下|
|CooldownSeconds / RangeSeconds|集約300、netsh 再取得600|
|RetentionDays / MaxMB / ReserveMB|当日含め14日、ログ2048、空き512。レポートと状態ファイルは対象外|
|Top / ProcessLimit|TCP・UDP各20位の和集合、プロセス合計2000以上で警告|
|Spike|通常間隔の2倍以内で TCP または UDP が1500以上増加|
|GrowthStep / GrowthSamples|全プロセス合計ハンドルが100以上増加する区間が6回連続|
|Thresholds|警告・重大の順で以上判定。TCP_Total、UDP_Total、DNSHandles は5000/10000、Usage は70/90%、TCP_CloseWait は100/500、Failures は3/5|
|Events|Log、Provider、Id の組を追加。System の Tcpip 4231 と4266は必須|

追加例は {"Log":"System","Provider":"Microsoft-Windows-WHEA-Logger","Id":17}。環境のイベントビューアーでプロバイダーとチャンネルを確認する。設定後は再起動。閾値は調査用の仮値。
