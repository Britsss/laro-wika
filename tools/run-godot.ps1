param([switch]$Fixture, [switch]$Editor, [switch]$Verify, [switch]$VerifyLearning, [switch]$VerifyReadAloud, [switch]$VerifyEightGames, [switch]$VerifyPanelistFeedback, [switch]$VerifyOffline)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$godot = Join-Path $repoRoot '.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe'
if (-not (Test-Path -LiteralPath $godot)) { throw 'Install Godot 4.7.2 in .tools/godot-4.7.2, or open apps/student-godot/project.godot with that version.' }
$arguments = @('--path', (Join-Path $repoRoot 'apps\student-godot'))
if ($Editor) { $arguments += '--editor' }
if ($Verify) {
  $env:LW_QA_OUTPUT = Join-Path $repoRoot 'output\account-native'
  $arguments += @('--script', 'res://tests/account_flow.gd')
}
if ($VerifyLearning) {
  $env:LW_QA_OUTPUT = Join-Path $repoRoot 'output\learning-native'
  $arguments += @('--script', 'res://tests/learning_flow.gd')
}
if ($VerifyReadAloud) {
  $arguments += @('--log-file', (Join-Path $repoRoot 'output\read-aloud-tests.log'), '--script', 'res://tests/read_aloud.gd')
}
if ($VerifyPanelistFeedback) {
  $arguments += @('--log-file', (Join-Path $repoRoot 'output/panelist-feedback-tests.log'), '--script', 'res://tests/panelist_feedback.gd')
}
if ($VerifyEightGames) {
  if (-not (Test-Path -LiteralPath (Join-Path $repoRoot 'output/grade6/native-test-content.json'))) { throw 'Run pnpm content:review before the eight-game native checks.' }
  $arguments += @('--script', 'res://tests/eight_games.gd')
}
if ($VerifyOffline) {
  $env:LW_QA_OUTPUT = Join-Path $repoRoot 'output/offline-native'
  $arguments = @('--headless') + $arguments
  $arguments += @('--log-file', (Join-Path $repoRoot 'output/offline-learning.log'), '--script', 'res://tests/offline_learning.gd')
}
if ($Fixture -or $Verify -or $VerifyLearning -or $VerifyEightGames -or $VerifyOffline) { $arguments += @('--', '--fixture') }
& $godot @arguments
exit $LASTEXITCODE
