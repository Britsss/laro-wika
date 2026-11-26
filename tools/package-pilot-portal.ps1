param([switch]$AllowUnconfigured)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location -LiteralPath $repoRoot
try {
  & (Join-Path $PSScriptRoot 'check-pilot-config.ps1') -AllowUnconfigured:$AllowUnconfigured
  if (-not $AllowUnconfigured) {
    $envFile = Join-Path $repoRoot '.env.local'
    if (-not (Test-Path -LiteralPath $envFile)) { throw 'Create ignored .env.local with public Vite configuration before packaging.' }
    $values = @{}
    foreach ($line in Get-Content -LiteralPath $envFile) {
      if ($line -match '^\s*(VITE_SUPABASE_URL|VITE_SUPABASE_PUBLISHABLE_KEY)\s*=\s*(.*?)\s*$') { $values[$Matches[1]] = $Matches[2].Trim('"', "'") }
    }
    $native = Get-Content -LiteralPath 'apps/student-godot/config/public.cfg' -Raw
    $nativeKey = [regex]::Match($native, '(?m)^publishable_key="([^"\r\n]*)"').Groups[1].Value
    if ($values['VITE_SUPABASE_URL'] -ne 'https://wsyzvaukhyclkjtyjezr.supabase.co' -or $values['VITE_SUPABASE_PUBLISHABLE_KEY'] -ne $nativeKey) { throw 'Portal and native public configuration must use the same verified project and publishable key.' }
    if ($env:VITE_SUPABASE_URL -and $env:VITE_SUPABASE_URL -ne $values['VITE_SUPABASE_URL']) { throw 'Conflicting Vite URL override.' }
    if ($env:VITE_SUPABASE_PUBLISHABLE_KEY -and $env:VITE_SUPABASE_PUBLISHABLE_KEY -ne $nativeKey) { throw 'Conflicting Vite key override.' }
  }
  & pnpm build
  if ($LASTEXITCODE -ne 0) { throw 'Portal build failed.' }
  $name = if ($AllowUnconfigured) { 'Teacher-Portal-Unconfigured.zip' } else { 'Teacher-Portal-Pilot.zip' }
  New-Item -ItemType Directory -Force -Path 'build' | Out-Null
  $archive = Join-Path $repoRoot ('build\' + $name)
  Compress-Archive -Path 'dist/teacher-web/*' -DestinationPath $archive -Force
  if (-not $AllowUnconfigured) {
    & node tools/beta-security.mjs --portal-only
    if ($LASTEXITCODE -ne 0) { throw 'Packaged portal security verification failed.' }
  }
  Get-FileHash -LiteralPath $archive -Algorithm SHA256 | Select-Object Hash,Path
  Write-Output 'Upload only the archive contents to the InfinityFree website root after backing up the existing website. This command does not deploy.'
} finally { Pop-Location }
