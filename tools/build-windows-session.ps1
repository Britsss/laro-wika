param([switch]$DownloadCompiler)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$tools = Join-Path $repoRoot '.tools/windows-session'
$godot = Join-Path $repoRoot '.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe'
$zig = Join-Path $tools 'zig-x86_64-windows-0.14.1/zig.exe'
New-Item -ItemType Directory -Force -Path $tools | Out-Null
if (-not (Test-Path -LiteralPath $zig)) {
    if (-not $DownloadCompiler) { throw 'Compiler missing. Run tools/build-windows-session.ps1 -DownloadCompiler once.' }
    $archive = Join-Path $tools 'zig-0.14.1.zip'
    Invoke-WebRequest -Uri 'https://ziglang.org/download/0.14.1/zig-x86_64-windows-0.14.1.zip' -OutFile $archive
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne '554f5378228923ffd558eac35e21af020c73789d87afeabf4bfd16f2e6feed2c') { throw 'Compiler checksum mismatch' }
    Expand-Archive -LiteralPath $archive -DestinationPath $tools -Force
}
if (-not (Test-Path -LiteralPath $godot)) { throw 'Install the project Godot 4.7.2 binary in .tools/godot-4.7.2 first.' }
$env:ZIG_GLOBAL_CACHE_DIR = Join-Path $tools 'cache'
$env:ZIG_LOCAL_CACHE_DIR = Join-Path $tools 'local-cache'
& $godot --headless --path $tools --log-file (Join-Path $tools 'header.log') --dump-gdextension-interface
if ($LASTEXITCODE -ne 0) { throw 'Cannot generate the matching Godot interface header' }
$destination = Join-Path $repoRoot 'apps/student-godot/addons/windows_secure_session/bin'
New-Item -ItemType Directory -Force -Path $destination | Out-Null
foreach ($variant in @('debug', 'release')) {
    $optimization = if ($variant -eq 'debug') { '-O0' } else { '-O2' }
    $binary = Join-Path $destination "windows_session.$variant.x86_64.dll"
    & $zig cc -target x86_64-windows-gnu -std=c11 -Wall -Wextra -Werror $optimization -shared (Join-Path $repoRoot 'native/windows-session/windows_session.c') -I $tools -lcrypt32 -o $binary
    if ($LASTEXITCODE -ne 0) { throw "Windows session $variant build failed" }
    Get-FileHash -LiteralPath $binary -Algorithm SHA256 | Select-Object Path, Hash
}
