# Pre-beta security acceptance

Run from the active prototype directory. Only the full `pnpm security:beta --online` report with `scope: beta` and `passed: true` clears distribution. Each run writes a separate redacted JSON report under `output/beta-security/`. Preserve that report with the exact APK, portal ZIP and reviewed evidence. Artifact hashes are SHA-256. Re-run after changing either package, hosted functions, migrations or auth settings.

## Prepare the candidate

1. Configure the designated Supabase development project and its public key using the existing pilot setup. Set `LW_BETA_BACKEND_REVISION` to the deployment record identifying function versions, latest migration and reviewed auth configuration. Keep this value identical for the hosted test and final check.
2. Set Godot's private release-signing variables `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER` and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` in the build environment. Set `LW_BETA_CERT_SHA256` from the trusted beta signing certificate record. Run `.\tools\export-android.ps1 -Beta`. The script verifies the resulting `build/Laro-Wika-Beta.apk`. The default export remains available for local debug testing.
3. Run `.\tools\package-pilot-portal.ps1` with the connected public configuration. This inspects `build/Teacher-Portal-Pilot.zip`. Verify the portal after normal deployment with `pnpm security:beta --online`. The live check reads the expected public assets, compares their bytes and checks the HTML response headers. The packaged CSP permits the designated backend and same-origin assets and denies framing.
4. Use only fictional classes, students and controlled inboxes for acceptance. Run `pnpm test:hosted-boundary` and `pnpm test:hosted` using the existing disposable-project preflight and two distinct teacher accounts. Preserve the passing hosted.json for this exact candidate. An interrupted hosted run requires the existing ledger reconciliation.

## Record acceptance evidence

Set `LW_BETA_REVIEW` to a private JSON file. Copy the full `target` object from the candidate report. Under `checks`, use the names below. Each entry has `status` (pass, fail or blocked), `evidence` (a path to a redacted evidence file relative to the prototype directory or absolute), and `sha256` (the lowercase SHA-256 of that file). On Windows use `(Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant()`. Keep screenshots, reports and logs free of names of real students, passwords, recovery codes and tokens.

| Check | Evidence required to record a pass |
| --- | --- |
| hostedIsolation | Provide the two-teacher runner's hosted.json. Verify distinct teachers can read their own roster, cross-teacher reads and changes are denied, students cannot open teacher operations, and the previous student password and session stop working after reset. Include the successful public boundary run in the release record. |
| teacherRecovery | Complete recovery in a controlled inbox. Confirm the old password fails, the new password works, and the used code cannot be reused. Record only outcomes. |
| formsAndUpload | Sign into the deployed portal and import the fictional template. Preview a fictional name containing literal markup, verify it is displayed as text, and confirm that invalid rows cannot be committed through the backend. On the app's lesson screen, enter a title containing literal markup and confirm the stored title displays literally. |
| credentialsAndLimits | Trace signup, password change, reset, recovery and the one-time credential handoff. Review server and client logs, reports and stored roster fields for the fictional secrets used. Supabase Auth owns the account passwords. Student temporary credentials are derived on demand from a server secret and password version. Verify retrieval is one-time. On an isolated controlled account, confirm login and password-change throttling at the configured limit and successful use after the 15-minute window. Record status codes and times only. Local service tests exercise expiry using the fixture database clock window. |
| privateDataReview | Review the release asset inventory and packaged data for school records or embedded credentials. Only the two reviewed fictional roster templates belong in the portal. Automated pattern checks supplement the inventory review. |
| dependencies | Run the npm and OSV scans below. Review any matches for shipped applicability and severity, including bundled native libraries/engine outside the package registries. Correct applicable high or critical findings and rebuild before repeating acceptance. |
| sharedAndroid | Install the verified APK on a physical shared device. Student A downloads a lesson, goes offline and queues progress. Confirm the pending-work warning, then choose **Discard work and sign out**. Reconnect, sign in as B, verify that A's downloads and pending work are absent, sync, and check the teacher report for B. B must receive no credit from A's discarded work. Record app hash, device/OS, steps and outcomes. |

## Dependency and regression commands

Run `pnpm audit --prod --audit-level high` for the web lockfile. Generate the resolved Android graph with the release build's Gradle/JDK/SDK environment, then query OSV using the Android graph and the backend Deno lock. Review the bundled Godot engine, plugin binaries and local AARs separately.

```powershell
.\apps\student-godot\android\build\gradlew.bat -p apps/student-godot/android/build --console=plain dependencies --configuration standardReleaseRuntimeClasspath *> output/beta-android-dependencies.txt
node tools/beta-dependencies.mjs
pnpm test
```

The local browser test uses fresh fixture and Vite servers as described in the project README. Run `pnpm test:browser` against them. The offline fixture journey is documented in OFFLINE_LEARNING.md. Local test results support the release review. The shared-device and deployed-account checks require separate evidence.

