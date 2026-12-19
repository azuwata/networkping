. "$PSScriptRoot\modules\Core.ps1"
if(!(Test-Path -LiteralPath "$storePath\runtime")){return [pscustomobject]@{Running=$false}}
$state=Read-State status
if(!$state){return [pscustomobject]@{Running=$false}}
if($state.Running){
 try{
  $handle=[IO.File]::Open("$storePath\runtime\monitor.lock",'Open','Read','None')
  $handle.Dispose()
  $state.Running=$false
 }catch [IO.IOException]{if(($_.Exception.HResult -band 65535) -ne 32){throw}}
}
$state
