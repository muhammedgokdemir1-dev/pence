# Pence.exe'yi ve kurulum dosyasını üretir. Çıktılar cikti\ klasörüne yazılır.
# Gerekli: Windows'un içindeki C# derleyicisi ve Inno Setup 6 (winget install JRSoftware.InnoSetup).
$ErrorActionPreference = 'Stop'
$kok = $PSScriptRoot
$cikti = Join-Path $kok 'cikti'
New-Item -ItemType Directory -Force -Path $cikti | Out-Null

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
& $csc /nologo /codepage:65001 /target:winexe /platform:anycpu /optimize+ `
    "/out:$cikti\Pence.exe" "/win32icon:$kok\uygulama\pence.ico" "/win32manifest:$kok\kaynak\Pence.manifest" `
    "/reference:$([psobject].Assembly.Location)" /reference:System.Windows.Forms.dll "$kok\kaynak\Pence.cs"
if ($LASTEXITCODE) { throw "Pence.exe derlenemedi ($LASTEXITCODE)" }

$iscc = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 bulunamadı. Kurmak için: winget install JRSoftware.InnoSetup' }
& $iscc /Qp "$kok\kurulum\Pence.iss"
if ($LASTEXITCODE) { throw "Kurulum dosyası derlenemedi ($LASTEXITCODE)" }

Get-ChildItem $cikti -File | Select-Object Name, Length, @{ n = 'SHA256'; e = { (Get-FileHash $_.FullName).Hash } } | Format-List
