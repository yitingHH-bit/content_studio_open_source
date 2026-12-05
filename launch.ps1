param([string]$GodotPath)
$ErrorActionPreference='Stop'
if(-not $GodotPath){
 foreach($candidate in @('godot4','godot')){
  $command=Get-Command $candidate -ErrorAction SilentlyContinue
  if($command){$GodotPath=$command.Source;break}
 }
}
if(-not $GodotPath -or -not(Test-Path -LiteralPath $GodotPath -PathType Leaf)){throw 'Pass -GodotPath to your Godot 4 executable / 请指定 Godot 4 可执行文件。'}
$dataFolder=Get-Item -LiteralPath (Join-Path $PSScriptRoot 'data')
if($dataFolder.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked data folders are not allowed in the public workspace.'}
$previousRoot=$env:CONTENT_STUDIO_PROJECT_ROOT
try{$env:CONTENT_STUDIO_PROJECT_ROOT=''; & $GodotPath --path $PSScriptRoot}
finally{$env:CONTENT_STUDIO_PROJECT_ROOT=$previousRoot}
