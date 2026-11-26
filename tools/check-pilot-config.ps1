param([switch]$AllowUnconfigured)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$config = Get-Content -LiteralPath (Join-Path $repoRoot 'apps\student-godot\config\public.cfg') -Raw
function Read-PublicValue([string]$Name) {
  $match = [regex]::Match($config, '(?m)^' + [regex]::Escape($Name) + '="([^"\r\n]*)"\s*$')
  if (-not $match.Success) { return '' }
  return $match.Groups[1].Value
}
$url = Read-PublicValue 'url'
$key = Read-PublicValue 'publishable_key'
$portal = Read-PublicValue 'teacher_portal_url'
if ($url -ne 'https://wsyzvaukhyclkjtyjezr.supabase.co') { throw 'Pilot exports must target the designated Supabase development project.' }
if ($portal -ne 'https://larotwika.freedev.app/') { throw 'Pilot exports require the configured HTTPS teacher portal.' }
if ($key.StartsWith('sb_secret_') -or $key -match 'service_role') { throw 'A server credential is forbidden in public configuration.' }
$valid = $key.StartsWith('sb_publishable_')
if ($key.StartsWith('eyJ')) {
  try {
    $payload = $key.Split('.')[1].Replace('-', '+').Replace('_', '/')
    $payload = $payload.PadRight($payload.Length + ((4 - $payload.Length % 4) % 4), '=')
    $claims = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
    if ($claims.role -ne 'anon') { throw 'Only an anonymous public key may be bundled.' }
    $valid = $claims.ref -eq 'wsyzvaukhyclkjtyjezr'
  } catch { throw 'Invalid public JWT configuration; no server key may be bundled.' }
}
if (-not $valid -or $key -match 'YOUR_|REPLACE_|PLACEHOLDER') {
  if (-not $AllowUnconfigured) { throw 'Connected APK blocked: add the verified project publishable key to public.cfg first.' }
  Write-Warning 'UNCONFIGURED diagnostic APK only. This artifact cannot establish hosted readiness.'
}
$godot = Join-Path $repoRoot '.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe'
if (-not (Test-Path -LiteralPath $godot)) { throw 'The matching Godot runtime is required to verify its actual ConfigFile parser before packaging.' }
$parseArgs = @('--headless','--path',(Join-Path $repoRoot 'apps/student-godot'),'--script','res://tests/config_check.gd')
if ($AllowUnconfigured) { $parseArgs += @('--','--allow-unconfigured') }
& $godot @parseArgs
if ($LASTEXITCODE -ne 0) { throw 'Godot could not parse the public backend settings. Use semicolon comments in public.cfg.' }
Write-Output 'Public configuration check complete. Hosted deployment and device acceptance are separate checks.'
