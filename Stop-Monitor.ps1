. "$PSScriptRoot\modules\Core.ps1"
$s=& "$PSScriptRoot\Get-Status.ps1"
if($s.Running -and $s.Token -match '^[a-f0-9]{32}$'){
 [IO.File]::Open("$storePath\runtime\$($s.Token).stop",'OpenOrCreate').Dispose()
 '停止を要求しました。'
}else{'停止中です。'}
