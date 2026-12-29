# Fabrique Basyam pour Windows. À lancer sous Windows, depuis basyam_flutter :
#   powershell -ExecutionPolicy Bypass -File windows\installateur\compiler.ps1
# Prérequis : Flutter 3.50.4, Visual Studio 2022 ou plus récent avec
# « Développement Desktop en C++ », et Inno Setup 6 pour l'installateur.
param([string]$Serveur = "")
$ErrorActionPreference = "Stop"
function Verifier($quoi) { if ($LASTEXITCODE -ne 0) { throw "Échec : $quoi" } }

Set-Location (Join-Path $PSScriptRoot "..\..")
$version = ((Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value)

flutter pub get; Verifier "dépendances"
$options = @("build", "windows", "--release")
if ($Serveur) { $options += "--dart-define=BASYAM_SERVEUR=$Serveur" }
flutter @options; Verifier "compilation"

New-Item -ItemType Directory -Force build\installateur | Out-Null
Compress-Archive -Force -Path build\windows\x64\runner\Release\* -DestinationPath "build\installateur\Basyam-v$version-windows-x64-portable.zip"

$webview = "build\MicrosoftEdgeWebview2Setup.exe"
Invoke-WebRequest "https://go.microsoft.com/fwlink/p/?LinkId=2124703" -OutFile $webview
$signature = Get-AuthenticodeSignature $webview
if ($signature.Status -ne "Valid" -or $signature.SignerCertificate.Subject -notmatch "O=Microsoft Corporation") {
  throw "Le programme WebView2 téléchargé n'est pas signé par Microsoft."
}
$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iscc) {
  & $iscc "/DVersion=$version" windows\installateur\basyam.iss; Verifier "installateur"
} else {
  Write-Warning "Inno Setup 6 introuvable : seule la version portable a été créée."
}
Get-ChildItem build\installateur
