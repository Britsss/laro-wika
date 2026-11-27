param([string]$AndroidSdk = $env:ANDROID_HOME)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$cache = Join-Path $root '.tools'
$source = Join-Path $cache 'whisper-android-source'
$pythonDeps = Join-Path $cache 'whisper-build-python'
$commit = '5e78812f358f3add133e7e90a881b75b8666c4c8'
$ndkVersion = '29.0.14206865'
if (-not $AndroidSdk) { throw 'Set ANDROID_HOME to the Android SDK before building Whisper.' }
$ndk = Join-Path $AndroidSdk "ndk/$ndkVersion"
if (-not (Test-Path -LiteralPath (Join-Path $ndk 'source.properties'))) {
  $sdkManager = Join-Path $AndroidSdk 'cmdline-tools/latest/bin/sdkmanager.bat'
  if (-not (Test-Path -LiteralPath $sdkManager)) { throw "Install Android NDK $ndkVersion using the Android SDK Manager." }
  & $sdkManager "--sdk_root=$AndroidSdk" "ndk;$ndkVersion"
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $ndk 'source.properties'))) { throw "Android NDK $ndkVersion installation failed." }
}
if (-not (Test-Path -LiteralPath (Join-Path $source '.git'))) {
  & git -c advice.detachedHead=false clone --depth 1 --branch v2.0.3 --recurse-submodules --shallow-submodules https://github.com/appsinacup/godot-whisper.git $source
  if ($LASTEXITCODE -ne 0) { throw 'Could not fetch the pinned Godot Whisper source.' }
}
$revision = & git -C $source rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $revision -ne $commit) { throw 'The cached Godot Whisper source is at an unexpected revision.' }
$submodules = & git -C $source ls-tree HEAD:thirdparty
if ($LASTEXITCODE -ne 0) { throw 'Could not read the pinned Whisper submodule revisions.' }
$pinnedSubmodules = @{}
foreach ($line in $submodules) {
  if ($line -match '^160000 commit ([0-9a-f]+)\s+(.+)$') {
    $pinnedSubmodules[(Join-Path $source "thirdparty/$($Matches[2])")] = $Matches[1]
  }
}
if ($pinnedSubmodules.Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $_ '.git')) }) {
  & git -C $source submodule update --init --recursive --depth 1
  if ($LASTEXITCODE -ne 0) { throw 'Could not fetch the pinned Whisper submodules.' }
}
foreach ($module in $pinnedSubmodules.Keys) {
  $revision = & git -C $module rev-parse HEAD
  if ($LASTEXITCODE -ne 0 -or $revision -ne $pinnedSubmodules[$module]) { throw "Unexpected Whisper submodule revision for $module." }
}
if (-not (Test-Path -LiteralPath (Join-Path $pythonDeps 'scons-4.10.1.dist-info'))) {
  & python -m pip install --target $pythonDeps 'scons==4.10.1'
  if ($LASTEXITCODE -ne 0) { throw 'Could not install SCons 4.10.1.' }
}

# Link-time checks catch unresolved private symbols before the APK reaches a device.
$sconstruct = Join-Path $source 'SConstruct'
$contents = Get-Content -LiteralPath $sconstruct -Raw
$linkFlags = '    env.Append(LINKFLAGS=["-Wl,--no-undefined", "-Wl,-z,max-page-size=16384"])'
if (-not $contents.Contains($linkFlags)) {
  $anchor = 'if env["platform"] in ["macos", "ios"]:' + "`n    library = env.SharedLibrary("
  $contents = $contents.Replace("`r`n", "`n")
  if (-not $contents.Contains($anchor)) { throw 'The Whisper build file does not match the pinned version.' }
  $patched = $contents.Replace($anchor, 'if env["platform"] == "android":' + "`n$linkFlags`n`n$anchor")
  Set-Content -LiteralPath $sconstruct -Value $patched -Encoding utf8 -NoNewline
}

# The upstream FP16 NEON guard also hides the float32 loader on baseline ARM64.
# Supply a portable conversion when the chip's vector FP16 instructions are unavailable.
$sgemm = Join-Path $source 'thirdparty/whisper.cpp/ggml/src/ggml-cpu/llamafile/sgemm.cpp'
$fallback = @'
#if defined(__ANDROID__) && defined(__ARM_NEON) && !defined(__ARM_FEATURE_FP16_VECTOR_ARITHMETIC)
template <> inline float32x4_t load(const ggml_fp16_t *p) {
    float values[4];
    for (int i = 0; i < 4; ++i) {
        values[i] = GGML_CPU_FP16_TO_FP32(p[i]);
    }
    return vld1q_f32(values);
}
#endif

'@
$kernel = (Get-Content -LiteralPath $sgemm -Raw).Replace("`r`n", "`n")
$fallback = $fallback.Replace("`r`n", "`n")
if (-not $kernel.Contains($fallback)) {
  $anchor = "#endif // __ARM_NEON`n`n#if defined(__VXE__) || defined(__VXE2__)`n"
  if (-not $kernel.Contains($anchor)) { throw 'The Whisper FP16 loader does not match the pinned version.' }
  $start = "#endif // __ARM_NEON`n`n"
  $kernel = $kernel.Replace($anchor, $start + $fallback + "`n" + $anchor.Substring($start.Length))
  Set-Content -LiteralPath $sgemm -Value $kernel -Encoding utf8 -NoNewline
}
$profile = Join-Path $source 'android-build-profile.json'
@{
  enabled_classes = @('AudioServer', 'Engine', 'FileAccess', 'Mutex', 'Node', 'OS', 'ProjectSettings', 'Resource', 'ResourceFormatLoader', 'ResourceLoader', 'Thread', 'Time')
} | ConvertTo-Json | Set-Content -LiteralPath $profile -Encoding ascii

$savedNdk = $env:ANDROID_NDK_ROOT
$savedPython = $env:PYTHONPATH
$env:ANDROID_NDK_ROOT = (Resolve-Path -LiteralPath $ndk).Path
$env:PYTHONPATH = $pythonDeps
$jobs = [math]::Min([Environment]::ProcessorCount, 8)
Push-Location $source
try {
  foreach ($arch in @('arm64', 'x86_64')) {
    & python -c 'import SCons.Script; SCons.Script.main()' "platform=android" "arch=$arch" 'target=template_release' 'android_api_level=24' 'ANDROID_HOME=' 'build_profile=android-build-profile.json' "-j$jobs"
    if ($LASTEXITCODE -ne 0) { throw "Godot Whisper Android build failed for $arch." }
  }
} finally {
  Pop-Location
  $env:ANDROID_NDK_ROOT = $savedNdk
  $env:PYTHONPATH = $savedPython
}
