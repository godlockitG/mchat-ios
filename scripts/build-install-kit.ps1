param(
    [string]$OutFile = ""
)
# Собирает архив-комплект для установки и сборки на других устройствах:
# исходники + workflow GitHub Actions + скрипты установки. IPA собирается на macOS/CI.
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
if (-not $OutFile) { $OutFile = Join-Path $root "dist\mchat-ios-install-kit.zip" }
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $OutFile) | Out-Null

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path $OutFile) { Remove-Item $OutFile -Force }
$zip = [IO.Compression.ZipFile]::Open($OutFile, 'Create')
try {
    $skipDirs = @('dist', 'build', 'DerivedData', 'Payload', '.git')
    $files = Get-ChildItem -Path $root -Recurse -Force -File | Where-Object {
        $rel = $_.FullName.Substring($root.Length + 1)
        $parts = $rel -split '[\\/]'
        -not ($parts | Where-Object { $skipDirs -contains $_ }) -and
        $_.Name -notmatch '\.(ipa|xcodeproj|zip)$' -and
        $_.Name -notmatch '\.(p12|mobileprovision|cer|csr|key|b64)$'
    }
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($root.Length + 1).Replace('\', '/')
        $entry = $zip.CreateEntry("mchat-ios/$rel", [IO.Compression.CompressionLevel]::Optimal)
        $in = [IO.File]::OpenRead($f.FullName)
        try { $out = $entry.Open(); $in.CopyTo($out); $out.Dispose() } finally { $in.Dispose() }
    }
    # Готовый неподписанный IPA (если уже собран) — чтобы kit можно было ставить сразу.
    $ipa = Join-Path $root "dist\MChat.ipa"
    if (Test-Path $ipa) {
        $entry = $zip.CreateEntry("mchat-ios/dist/MChat.ipa", [IO.Compression.CompressionLevel]::Optimal)
        $in = [IO.File]::OpenRead($ipa)
        try { $out = $entry.Open(); $in.CopyTo($out); $out.Dispose() } finally { $in.Dispose() }
    }
} finally { $zip.Dispose() }
$mb = [math]::Round((Get-Item $OutFile).Length / 1KB, 1)
Write-Host "Готово: $OutFile ($mb КБ)"
