param([Parameter(Mandatory)][string]$Executable, [switch]$Remove)
$ErrorActionPreference = 'Stop'
$protocolPath = 'HKCU:/Software/Classes/onlineverify'
if ($Remove) { if (Test-Path $protocolPath) { Remove-Item -LiteralPath $protocolPath -Recurse }; exit }
$appPath = (Resolve-Path -LiteralPath $Executable).Path
if ([IO.Path]::GetExtension($appPath) -ne '.exe') { throw 'Expected the signed Verify executable.' }
$signature = Get-AuthenticodeSignature -LiteralPath $appPath
if ($signature.Status -ne 'Valid') { throw 'Verify requires a valid Authenticode signature before protocol registration.' }
New-Item -Path "$protocolPath/shell/open/command" -Force | Out-Null
Set-Item -LiteralPath $protocolPath -Value 'URL:24online Verify'
New-ItemProperty -LiteralPath $protocolPath -Name 'URL Protocol' -Value '' -Force | Out-Null
Set-Item -LiteralPath "$protocolPath/shell/open/command" -Value ('"' + $appPath + '" "%1"')
