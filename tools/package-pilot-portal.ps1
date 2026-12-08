param([switch]$AllowUnconfigured)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location -LiteralPath $repoRoot
$previousUrl = $env:VITE_SUPABASE_URL
$previousKey = $env:VITE_SUPABASE_PUBLISHABLE_KEY
try {
  & (Join-Path $PSScriptRoot 'check-pilot-config.ps1') -AllowUnconfigured:$AllowUnconfigured
  if (-not $AllowUnconfigured) {
    $envFile = Join-Path $repoRoot '.env.local'
    $values = @{}
    if (Test-Path -LiteralPath $envFile) {
      foreach ($line in Get-Content -LiteralPath $envFile) {
        if ($line -match '^\s*(VITE_SUPABASE_URL|VITE_SUPABASE_PUBLISHABLE_KEY)\s*=\s*(.*?)\s*$') { $values[$Matches[1]] = $Matches[2].Trim('"', "'") }
      }
    }
    $native = Get-Content -LiteralPath 'apps/student-godot/config/public.cfg' -Raw
    $nativeKey = [regex]::Match($native, '(?m)^publishable_key="([^"\r\n]*)"').Groups[1].Value
    $nativeUrl = 'https://wsyzvaukhyclkjtyjezr.supabase.co'
    if (($values.ContainsKey('VITE_SUPABASE_URL') -and $values['VITE_SUPABASE_URL'] -ne $nativeUrl) -or
        ($values.ContainsKey('VITE_SUPABASE_PUBLISHABLE_KEY') -and $values['VITE_SUPABASE_PUBLISHABLE_KEY'] -ne $nativeKey)) {
      throw 'Portal and native public configuration must use the same verified project and publishable key.'
    }
    if ($previousUrl -and $previousUrl -ne $nativeUrl) { throw 'Conflicting Vite URL override.' }
    if ($previousKey -and $previousKey -ne $nativeKey) { throw 'Conflicting Vite key override.' }
    $env:VITE_SUPABASE_URL = $nativeUrl
    $env:VITE_SUPABASE_PUBLISHABLE_KEY = $nativeKey
  }
  & pnpm build
  if ($LASTEXITCODE -ne 0) { throw 'Portal build failed.' }
  $name = if ($AllowUnconfigured) { 'Teacher-Portal-Unconfigured.zip' } else { 'Teacher-Portal-Pilot.zip' }
  New-Item -ItemType Directory -Force -Path 'build' | Out-Null
  $archive = Join-Path $repoRoot ('build\' + $name)
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $stagedArchive = Join-Path $repoRoot ('build\Teacher-Portal-' + [guid]::NewGuid() + '.zip')
  try {
    [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $repoRoot 'dist/teacher-web'), $stagedArchive)
    Move-Item -LiteralPath $stagedArchive -Destination $archive -Force
  } finally {
    if (Test-Path -LiteralPath $stagedArchive) { Remove-Item -LiteralPath $stagedArchive }
  }
  if (-not $AllowUnconfigured) {
    & node tools/beta-security.mjs --portal-only
    if ($LASTEXITCODE -ne 0) { throw 'Packaged portal security verification failed.' }
  }
  Get-FileHash -LiteralPath $archive -Algorithm SHA256 | Select-Object Hash,Path
  Write-Output 'Upload only the archive contents to the InfinityFree website root after backing up the existing website. This command does not deploy.'
} finally {
  $env:VITE_SUPABASE_URL = $previousUrl
  $env:VITE_SUPABASE_PUBLISHABLE_KEY = $previousKey
  Pop-Location
}
