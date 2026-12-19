$ErrorActionPreference='Stop'
$files=Get-ChildItem (Split-Path $PSScriptRoot) -Recurse -File -Filter *.ps1
$verbs=(Get-Verb).Verb
foreach($file in $files){
 $tokens=$errors=$null
 $tree=[Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
 if($errors){throw "$file $errors"}
 if([IO.File]::ReadAllBytes($file.FullName)[0] -ne 239){throw "BOM $file"}
 foreach($node in $tree.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]},$true)){
  if($node.Name.Split('-')[0] -notin $verbs){throw $node.Name}
 }
 foreach($node in $tree.FindAll({param($n) $n -is [Management.Automation.Language.CommandAst]},$true)){
  if($node.GetCommandName() -in 'Invoke-Expression','Set-ExecutionPolicy','Stop-Process','Set-NetIPInterface','Set-DnsClientServerAddress'){throw $node.Extent.Text}
 }
}
"Checked $($files.Count) scripts"
