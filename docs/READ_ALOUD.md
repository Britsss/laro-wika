# Filipino read-aloud practice

The student lesson reader includes optional **Magsanay bumasa** practice. Each page is split into passages of at most 30 whitespace-separated words, preferring sentence endings. Students select a passage, start listening, stop to request a final transcript, cancel, or retry.

Practice shows the top final transcript and word alignment: **Tugma**, **Hindi narinig**, **Dagdag na narinig**, and **Magkaiba**. Matching ignores case and punctuation while retaining Unicode letters, including ñ and accented letters. This compares transcription, not pronunciation quality. Recognition mistakes are possible; there is no pronunciation grade. Practice never completes reading, submits game answers, or changes progress/reports. Teacher previews exclude the practice panel.

## Availability and privacy

Students can also dictate an answer in **Isulat ang Salita**. On a device with an available speech service, tap **Sabihin ang sagot**, speak, then review or edit the recognized text. Only **Sagot ko na** submits the answer for normal grading. Typing during capture cancels it and keeps the learner's edit. Cancellation and recognition errors preserve the existing draft.

Android and Windows x64 use the multilingual Whisper model set to Tagalog. Recognition runs on the learner’s device, including in airplane mode. The Android APK includes the model and runtime, and Android asks for microphone permission when the learner starts speech practice for the first time.

The app opens the device’s microphone only after the learner starts a request. Select **Itigil** to start transcription, or recording stops at 30 seconds. For SteelSeries Sonar on Windows, select **SteelSeries Sonar - Microphone** under **Settings → System → Sound → Input**. Check microphone access in device settings if capture fails. Ordinary reading and typing remain available throughout. [Godot microphone input API](https://docs.godotengine.org/en/4.7/classes/class_audioserver.html#class-audioserver-method-get-input-frames)

Laro’t Wika keeps audio out of its files and transcripts out of its logs. Reading transcripts and unsubmitted dictated answers stay in workspace memory. Confirmed game answers follow the same storage and reporting path as typed answers.

Passage or page changes, navigation away, sign-out, suspension, and workspace destruction cancel capture. Android allows its permission dialog to finish. Request IDs prevent cancelled, timed-out, and stale callbacks from replacing current results.

## Build and run

For Windows, install Godot 4.7.2 and run these commands from the prototype root.

```powershell
.\tools\setup-whisper.ps1
.\tools\run-godot.ps1
```

Setup verifies and imports the Windows x64 DLL and multilingual `ggml-base-q5_1` weights. It can use predownloaded files via `-AddonArchive` and `-ModelFile`. Recognition runs offline after setup. [Godot Whisper v2.0.3](https://github.com/appsinacup/godot-whisper/releases/tag/v2.0.3) · [Multilingual weights](https://huggingface.co/ggerganov/whisper.cpp/blob/0b364b566045a405be7225ee1e415a073e04da77/ggml-base-q5_1.bin)

For Android, use Godot 4.7.2, JDK 17, Git, Python, Android platforms 35 and 36, and build-tools 36.1.0. Configure SDK paths through Godot's editor settings or `JAVA_HOME` and `ANDROID_HOME`. The first export fetches the pinned Whisper source and tools and builds with Android NDK r29.

```powershell
.\tools\export-android.ps1
```

The exporter builds Whisper for Android ARM64 and x86-64 with 16 KB ELF alignment, builds the secure-session plugin, and signs and verifies `build/Laro-Wika-Accounts-Debug.apk`. Android runs inference on the CPU. The bundled model adds about 57 MiB before compression. The ARM64 build includes a portable fallback for the FP16 loader used by Whisper. [Upstream ARM64 loading issue](https://github.com/appsinacup/godot-whisper/issues/102) · [Android page-size compatibility](https://developer.android.com/guide/practices/page-sizes)

## Acceptance evidence

Run the reader regression with `tools/run-godot.ps1 -VerifyReadAloud` and the dictation regression by passing `--script res://tests/tinig_sa_bentahan.gd` to Godot. For a recorded model check, run Godot with the student project and `--script res://tests/local_speech.gd -- <PCM16 WAV path> "<expected words>"`. This exercises the shared Whisper worker, silence handling, cancellation, and retry with recorded input. The short-answer sample is “magandang umaga,” recorded by LuzViMindaLife for Lingua Libre under CC BY-SA 4.0. [Recording and license](https://commons.wikimedia.org/wiki/File:LL-Q34057_(tgl)-LuzViMindaLife-magandang_umaga.wav)

For live Windows acceptance, read a passage and dictate an answer with networking disabled. Verify that stopping returns a transcript, cancellation preserves the answer draft, editing works before submission, and denied desktop microphone access produces actionable feedback.

The Windows microphone check successfully transcribed a spoken “Magandang umaga” through the SteelSeries Sonar input. The reader and all four Tinig sa Bentahan rounds also passed their scripted regression checks.

For physical Android acceptance, record the device model and Android version. With airplane mode on, verify microphone grant and denial, live Filipino transcription in both flows, backgrounding, cancellation, and retry.
