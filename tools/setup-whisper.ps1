param([switch]$Android, [string]$AddonArchive, [string]$ModelFile)
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$project = Join-Path $root 'apps/student-godot'
$godot = Join-Path $root '.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe'
if (-not (Test-Path -LiteralPath $godot)) { throw 'Install Godot 4.7.2 in .tools/godot-4.7.2 first.' }
$cache = Join-Path $root '.tools'
$archiveHash = '1F1D53DFC2AB486ECF1AF5BABFB989A59BF5FE70777A30FB8F073F53E5E3EE4A'
$modelHash = '422F1AE452ADE6F30A004D7E5C6A43195E4433BC370BF23FAC9CC591F01A8898'

function Assert-Hash([string]$Path, [string]$Expected) {
  if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Expected) {
    throw "Unexpected SHA256 for $Path. Use the pinned upstream file."
  }
}

function Get-VerifiedDownload([string]$Url, [string]$Path, [string]$Expected) {
  $partial = "$Path.download"
  Invoke-WebRequest -Uri $Url -OutFile $partial -UseBasicParsing
  Assert-Hash $partial $Expected
  Move-Item -LiteralPath $partial -Destination $Path -Force
}

if (-not $AddonArchive) {
  $AddonArchive = Join-Path $cache 'windows-speech-godot-whisper-v2.0.3.zip'
  if (-not (Test-Path -LiteralPath $AddonArchive)) {
    Get-VerifiedDownload 'https://github.com/appsinacup/godot-whisper/releases/download/v2.0.3/Godot_Whisper.zip' $AddonArchive $archiveHash
  }
}
if (-not $ModelFile) {
  $ModelFile = Join-Path $cache 'ggml-base-q5_1.bin'
  if (-not (Test-Path -LiteralPath $ModelFile)) {
    $localPrototypeModel = Join-Path $root 'apps/whisper-prototype/ggml-base-q5_1.bin'
    if (Test-Path -LiteralPath $localPrototypeModel) {
      $ModelFile = $localPrototypeModel
    } else {
      Get-VerifiedDownload 'https://huggingface.co/ggerganov/whisper.cpp/resolve/0b364b566045a405be7225ee1e415a073e04da77/ggml-base-q5_1.bin' $ModelFile $modelHash
    }
  }
}
Assert-Hash $AddonArchive $archiveHash
Assert-Hash $ModelFile $modelHash

$destination = Join-Path $project 'addons/local_speech/bin'
New-Item -ItemType Directory -Path $destination -Force | Out-Null
$libraries = [ordered]@{
  'windows.x86_64' = 'libgodot_whisper.windows.template_release.x86_64.dll'
}
if ($Android) {
  & (Join-Path $PSScriptRoot 'build-android-whisper.ps1')
  $libraries['android.arm64'] = 'libgodot_whisper.android.template_release.arm64.so'
  $libraries['android.x86_64'] = 'libgodot_whisper.android.template_release.x86_64.so'
  $nativeBuild = Join-Path $cache 'whisper-android-source/bin/addons/godot_whisper/bin'
  foreach ($name in @($libraries['android.arm64'], $libraries['android.x86_64'])) {
    Copy-Item -LiteralPath (Join-Path $nativeBuild $name) -Destination $destination -Force
  }
  $thirdParty = Join-Path $cache 'whisper-android-source/thirdparty'
  $notices = foreach ($relative in @('godot-cpp/LICENSE.md', 'whisper.cpp/LICENSE', 'libsamplerate/COPYING', 'opencl_headers/LICENSE', 'opencl_icd_loader/LICENSE')) {
    $relative.Split('/')[0]
    Get-Content -LiteralPath (Join-Path $thirdParty $relative) -Raw
  }
  $notices -join "`n`n" | Set-Content -LiteralPath (Join-Path $destination 'THIRD_PARTY_LICENSES.txt') -Encoding utf8
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $AddonArchive).Path)
try {
  $prefix = 'godot-whisper/addons/godot_whisper'
  $library = $libraries['windows.x86_64']
  $files = @(@{Entry = "$prefix/bin/$library"; Name = $library}, @{Entry = "$prefix/LICENSE"; Name = 'LICENSE'})
  foreach ($file in $files) {
    $entry = $archive.GetEntry($file.Entry)
    if ($null -eq $entry) { throw "Godot Whisper ZIP is missing $($file.Entry)." }
    $target = Join-Path $destination $file.Name
    if (Test-Path -LiteralPath $target) {
      $stream = $entry.Open()
      try { $expected = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
      finally { $stream.Dispose() }
      if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq $expected) { continue }
    }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
  }
} finally {
  $archive.Dispose()
}
$installedModel = Join-Path $destination 'ggml-base-q5_1.bin'
if (-not (Test-Path -LiteralPath $installedModel) -or (Get-FileHash -LiteralPath $installedModel -Algorithm SHA256).Hash -ne $modelHash) {
  Copy-Item -LiteralPath $ModelFile -Destination $installedModel -Force
}
$mappings = foreach ($platform in $libraries.Keys) { "$platform = `"$($libraries[$platform])`"" }
$descriptor = Join-Path $destination 'local_speech.gdextension'
if ($Android -or -not (Test-Path -LiteralPath $descriptor)) {
@"
[configuration]
entry_symbol = "godot_whisper_library_init"
compatibility_minimum = "4.2"

[libraries]
$($mappings -join "`n")
"@ | Set-Content -LiteralPath $descriptor -Encoding ascii
}

# Retire the previous generated descriptor so only one extension registers SpeechToText.
$oldDescriptor = Join-Path $project 'addons/windows_speech/bin/windows_speech.gdextension'
if (Test-Path -LiteralPath $oldDescriptor) {
  Move-Item -LiteralPath $oldDescriptor -Destination "$oldDescriptor.disabled" -Force
}

& $godot --headless --path $project --import
if ($LASTEXITCODE -ne 0) { throw 'Godot could not import the local Whisper extension.' }
Write-Output 'Local Whisper is ready.'
