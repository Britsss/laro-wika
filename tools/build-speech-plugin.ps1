param(
  [string]$JavaSdk = $env:JAVA_HOME,
  [string]$AndroidSdk = $env:ANDROID_HOME
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$project = Join-Path $repoRoot 'apps\student-godot'
$cache = Join-Path $repoRoot '.tools\speech-build'
New-Item -ItemType Directory -Force -Path $cache | Out-Null

# Read only tool locations from editor settings, never credentials.
$settings = Join-Path $env:APPDATA 'Godot\editor_settings-4.7.tres'
if (Test-Path -LiteralPath $settings) {
  foreach ($line in Get-Content -LiteralPath $settings) {
    if (-not $JavaSdk -and $line -match '^export/android/java_sdk_path = "(.*)"$') { $JavaSdk = $Matches[1].Replace('\\', '\') }
    if (-not $AndroidSdk -and $line -match '^export/android/android_sdk_path = "(.*)"$') { $AndroidSdk = $Matches[1].Replace('\\', '\') }
  }
}
if (-not $JavaSdk -or -not (Test-Path -LiteralPath (Join-Path $JavaSdk 'bin\java.exe'))) { throw 'Set JAVA_HOME or -JavaSdk to a JDK 17 installation.' }
if (-not $AndroidSdk -or -not (Test-Path -LiteralPath $AndroidSdk)) { throw 'Set ANDROID_HOME or -AndroidSdk to the Android SDK installation.' }
$env:JAVA_HOME = $JavaSdk
$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
$env:GRADLE_USER_HOME = Join-Path $repoRoot '.tools\gradle'

$androidBuild = Join-Path $project 'android\build'
$versionMarker = Join-Path $project 'android\.build_version'
if ((Test-Path -LiteralPath (Join-Path $androidBuild 'gradlew.bat')) -and
    ((-not (Test-Path -LiteralPath $versionMarker)) -or (Get-Content -LiteralPath $versionMarker -Raw).Trim() -ne '4.7.2.stable')) {
  throw 'The existing Android Gradle template is not marked as Godot 4.7.2.stable. Install the matching template through Godot before building.'
}
if (-not (Test-Path -LiteralPath (Join-Path $androidBuild 'gradlew.bat'))) {
  $template = Join-Path $cache 'templates.tpz'
  $sums = Join-Path $cache 'SHA512-SUMS.txt'
  $release = 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable'
  if (-not (Test-Path -LiteralPath $template)) { Invoke-WebRequest "$release/Godot_v4.7.2-stable_export_templates.tpz" -OutFile $template }
  if (-not (Test-Path -LiteralPath $sums)) { Invoke-WebRequest "$release/SHA512-SUMS.txt" -OutFile $sums }
  $sumLine = @(Get-Content -LiteralPath $sums | Where-Object { $_ -match '\s+\*?Godot_v4.7.2-stable_export_templates.tpz$' })
  if ($sumLine.Count -ne 1) { throw 'Missing official export-template checksum.' }
  $expected = ($sumLine[0] -split '\s+')[0]
  if ((Get-FileHash -LiteralPath $template -Algorithm SHA512).Hash -ne $expected) { throw 'Official export-template checksum mismatch. Remove the cached download and retry.' }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $archive = [System.IO.Compression.ZipFile]::OpenRead($template)
  try {
    $source = @($archive.Entries | Where-Object FullName -eq 'templates/android_source.zip')
    if ($source.Count -ne 1) { throw 'Official archive lacks android_source.zip.' }
    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($source[0], (Join-Path $cache 'android_source.zip'), $true)
  } finally { $archive.Dispose() }
  Expand-Archive -LiteralPath (Join-Path $cache 'android_source.zip') -DestinationPath $androidBuild -Force
}
# Godot normally creates these markers when installing its Gradle template through the editor.
Set-Content -LiteralPath (Join-Path $project 'android\.build_version') -Value '4.7.2.stable' -NoNewline
Set-Content -LiteralPath (Join-Path $project 'android\.gdignore') -Value '' -NoNewline
# A persistent Gradle daemon can retain the console exporter's inherited pipe on Windows.
# Keep export compilation in a single-use process so the exporter returns after packaging.
$gradleProperties = Join-Path $androidBuild 'gradle.properties'
$properties = Get-Content -LiteralPath $gradleProperties -Raw
if ($properties -notmatch '(?m)^org.gradle.daemon=false\s*$') { Add-Content -LiteralPath $gradleProperties -Value "`norg.gradle.daemon=false" }
if ($properties -notmatch '(?m)^kotlin.compiler.execution.strategy=in-process\s*$') { Add-Content -LiteralPath $gradleProperties -Value 'kotlin.compiler.execution.strategy=in-process' }

$native = Join-Path $repoRoot 'native\filipino-speech'
& (Join-Path $androidBuild 'gradlew.bat') -p $native --no-daemon assembleDebug assembleRelease
if ($LASTEXITCODE -ne 0) { throw 'Filipino speech plugin build failed.' }
$destination = Join-Path $project 'addons\filipino_speech\bin'
New-Item -ItemType Directory -Force -Path $destination | Out-Null
foreach ($variant in @('debug', 'release')) {
  Copy-Item -LiteralPath (Join-Path $native "build\outputs\aar\filipino-speech-$variant.aar") -Destination $destination -Force
}

$sessionNative = Join-Path $repoRoot 'native\secure-session'
& (Join-Path $androidBuild 'gradlew.bat') -p $sessionNative --no-daemon assembleDebug assembleRelease
if ($LASTEXITCODE -ne 0) { throw 'Secure session plugin build failed.' }
$sessionDestination = Join-Path $project 'addons\secure_session\bin'
New-Item -ItemType Directory -Force -Path $sessionDestination | Out-Null
foreach ($variant in @('debug', 'release')) {
  Copy-Item -LiteralPath (Join-Path $sessionNative "build\outputs\aar\secure-session-$variant.aar") -Destination $sessionDestination -Force
}
