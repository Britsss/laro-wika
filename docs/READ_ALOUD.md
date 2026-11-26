# Filipino read-aloud practice

The student lesson reader includes optional **Magsanay bumasa** practice. Each page is split into passages of at most 30 whitespace-separated words, preferring sentence endings. Students select a passage, start listening, stop to request a final transcript, cancel, or retry. The installed Android speech service receives an explicit `fil-PH` request with the free-form language model.

Practice shows the top final transcript and word alignment: **Tugma**, **Hindi narinig**, **Dagdag na narinig**, and **Magkaiba**. Matching ignores case and punctuation while retaining Unicode letters, including ñ and accented letters. This compares transcription, not pronunciation quality. Recognition mistakes are possible; there is no pronunciation grade. Practice never completes reading, submits game answers, or changes progress/reports. Teacher previews exclude the practice panel.

## Availability and privacy

Students can also dictate an answer in **Isulat ang Salita**. On a device with an available speech service, tap **Sabihin ang sagot**, speak, then review or edit the recognized text. Only **Sagot ko na** submits the answer for normal grading. Typing during capture cancels it and keeps the learner's edit. Cancellation and recognition errors preserve the existing draft.

On Android 13 and later, the app requests the recognized Filipino or Tagalog tag advertised by the provider, preferring `fil-PH` when available. Providers that identify Tagalog as `tl-PH` can receive that tag.

Android is the first supported platform. Desktop displays an unavailable message while normal reading remains usable. Android needs an installed recognition service supporting Filipino; availability varies by device/provider. API 33+ checks language support where supported by the service. Empty capability lists and services that cannot check capabilities are treated as inconclusive, with runtime language errors surfaced. Earlier Android versions validate the explicitly requested language at recognition time. The app does not select an alternative language or automatically download a speech model.

The first start in a workspace explains that the speech provider may process voice online, then requests microphone permission. Audio passes directly through Android's recognition API. Laro’t Wika keeps audio out of its files and transcripts out of its logs. Reading transcripts and unsubmitted dictated answers stay in workspace memory. Confirmed game answers follow the same storage and reporting path as typed answers. The device's speech provider controls its own processing and retention policies.

Sessions expire after 30 seconds, including preparation/permission and final-result processing. Passage/page changes, navigation away, sign-out, suspension, and workspace destruction cancel capture. Request IDs remain unique across workspace instances; cancelled, timed-out and stale callbacks cannot replace another passage's results. Retries discard the previous transcript. Recognition errors never block ordinary reading or its explicit completion control.

## Build and run

Use Godot 4.7.2 and JDK 17. Configure the JDK/Android SDK through Godot's editor settings, `JAVA_HOME`/`ANDROID_HOME`, or the build helper's `-JavaSdk`/`-AndroidSdk` arguments. The plugin compiles against Android platform 35; the official Godot Gradle template requires platform 36 and build-tools 36.1.0. Install those SDK packages before export. Gradle may install its default library build-tools dependency too. Accept applicable SDK licenses locally.

```powershell
.\tools\run-godot.ps1 -VerifyReadAloud
.\tools\export-android.ps1
```

The speech build helper downloads the official Godot export-template archive when the Gradle template is absent and verifies its published SHA512 checksum before extracting `android_source.zip`. The first build requires internet for Gradle/Maven dependencies. Generated templates, dependency caches and AARs are ignored. Kotlin source is under `native/filipino-speech`; the Godot v2 export plugin packages its AAR and Kotlin runtime. `export-android.ps1` builds both AAR variants, exports the debug APK, and verifies its signature. The APK remains `build/Laro-Wika-Accounts-Debug.apk`, version `0.4.0-read-aloud`.

The fake adapter exists only under excluded `tests/`. Production does not expose a switch to simulate recognition. `ReadAloudText.gd` handles passage splitting/alignment, `ReadAloudSession.gd` owns temporary state, `FilipinoSpeech.gd` bridges Android, and `ReadAloudPanel.gd` renders the optional reader panel.

## Acceptance evidence

Automated checks cover passage limits/boundaries, whitespace, Unicode letters, punctuation/case, repeated words, insertions/omissions/substitutions, empty input, disclosure, permission/error states, stop/retry, timeout, cancellation, stale callbacks, page/passage changes, suspension, reader exit, sign-out, preview exclusion and unavailable devices. Native captures use fictional text under ignored `output/read-aloud/`.

Local verification on 28 October 2026: **52 read-aloud checks with five captures**, **554 native account assertions**, **285 native learning assertions**, and **27 account/entry/learning service test groups** passed. The captures include 320-, 390-, 480- and 720-pixel widths; selected listening/comparison/narrow views were visually inspected. Both Kotlin AAR variants compiled. The final debug APK passed `apksigner` verification; its packaged DEX contains the speech plugin, its manifest requests microphone permission while marking microphone hardware optional, and exported test scripts are absent. Final APK SHA256: `F738B18C3D10460E5CAF4A1815976501268A8FD8CB917F49BC3B8D2C5A75A5C9`. The export helper also avoids persistent Gradle daemons retaining the Windows console exporter's output pipe.

Physical Android acceptance remains separate. Record device model, Android version, recognition service/version, and configured language support. Using fictional lesson text, verify permission grant/denial/permanent denial; Filipino recognition and comparison; stop/cancel/retry; page/passage navigation during capture; background/resume; offline/network failure; unsupported/missing Filipino; and ordinary reading/completion afterward. No connected device means these behaviors must remain explicitly unverified; desktop fixtures and a signed APK do not establish device readiness.

Hosted Supabase setup remains pending and is not changed or validated by this feature.
