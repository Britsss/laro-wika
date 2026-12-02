"""Capture the current student workspace without hosted accounts."""
from studio_gallery import capture, catalog, replace_once

TABS = {
    "Home": "home home-empty home-resume home-games home-punla home-finished student-loading retry offline home-no-class",
    "Aralin": "lessons lessons-empty lessons-bookmark lessons-sequence overview overview-done reader reader-large reader-last glossary definition narration-preparing narration-speaking narration-unavailable narration-failed narration-muted narration-microphone read-aloud pending-save speech-idle speech-disclosure speech-permission speech-preparing speech-listening speech-processing speech-result speech-denied speech-timeout speech-silence speech-audio speech-recognizer speech-busy speech-unavailable",
    "Laro": "gallery-locked gallery-ready gallery-empty standalone-ready legacy-question legacy-selected legacy-feedback legacy-review legacy-answers game-answer-correct game-answer-wrong story-passage-closed typed-answer-keyboard dictation-consent dictation-permission dictation-preparing dictation-listening dictation-processing dictation-transcript dictation-denied dictation-unavailable narration-instructions flash-revealed flash-cards paused time-expired session-recovery game-resume-ready game-result-ready untimed pending-result pending-legacy legacy-feedback-pending activity-pending-answer offline-timed offline-missing",
    "Progreso": "progress progress-empty progress-records progress-assessment-sync progress-offline badges achievement-notice achievement-backfill badges-unavailable",
    "Ako": "profile profile-name-required profile-name-saved profile-large profile-reduced profile-muted audio-settings profile-help account-password password-validation password-current-incorrect password-keyboard password-saved profile-signout offline-exit",
}
CONDITIONS = {
    "Empty": "home-empty home-no-class lessons-empty gallery-empty progress-empty",
    "Loading": "student-loading speech-permission speech-preparing speech-processing",
    "Recovery": "retry session-recovery badges-unavailable speech-denied speech-timeout speech-silence speech-audio speech-recognizer speech-busy",
    "Unavailable": "speech-unavailable offline-missing",
    "Offline": "offline offline-timed progress-offline",
    "Pending sync": "pending-save pending-result pending-legacy legacy-feedback-pending activity-pending-answer progress-assessment-sync",
    "Locked": "lessons-sequence gallery-locked",
    "Resume": "home-resume lessons-bookmark game-resume-ready paused",
    "Ready": "home-games home-punla gallery-ready standalone-ready speech-idle",
    "Completed": "home-finished overview-done progress-records badges achievement-backfill",
    "Reading": "overview reader reader-large reader-last glossary definition read-aloud",
    "Narration": "narration-preparing narration-speaking narration-unavailable narration-failed narration-muted narration-microphone narration-instructions",
    "Dictation": "dictation-consent dictation-permission dictation-preparing dictation-listening dictation-processing dictation-transcript dictation-denied dictation-unavailable",
    "Playing": "legacy-question legacy-selected flash-revealed speech-listening story-passage-closed",
    "Feedback": "legacy-feedback speech-result game-answer-correct game-answer-wrong time-expired",
    "Results": "legacy-review legacy-answers flash-cards game-result-ready",
    "Practice": "untimed",
    "Confirmation": "speech-disclosure profile-signout offline-exit",
    "Settings": "profile-large profile-reduced profile-muted audio-settings profile-help account-password",
    "Validation": "profile-name-required password-validation password-current-incorrect",
    "Keyboard": "typed-answer-keyboard password-keyboard",
    "Success": "profile-name-saved password-saved achievement-notice",
}
GAME_CONDITIONS = {
    "ready": "Ready", "play": "Playing", "selected": "Playing", "feedback": "Feedback",
    "result": "Results", "answers": "Results", "practice": "Practice",
}
DESKTOP_TABS = {"home", "lessons", "gallery-ready", "progress", "profile"}


def adapt(walk):
    walk = replace_once(walk, '\t\t\t"speech-denied","speech-timeout": adapter.error.emit(session.request_id,"permission" if id == "speech-denied" else "timeout")',
                        '''\t\t\t"speech-denied","speech-timeout","speech-silence","speech-audio","speech-recognizer","speech-busy":
\t\t\t\tadapter.error.emit(session.request_id,"permission" if id == "speech-denied" else id.trim_prefix("speech-"))''')
    walk = replace_once(walk, '{"lesson_id":LEGACY,"complete":true,"score":0,"total":2}',
                        '{"id":"gallery-zero","lesson_id":LEGACY,"complete":true,"score":0,"total":2}')
    walk = replace_once(walk, '\tvar routes: Array = ws._tab_routes()', '''\troot.get_node("KeyboardLayout")._set_test_height(0)
\troot.get_node("GameAudio").set_preference("muted", false, false)
\troot.get_node("GameAudio").set_microphone(false)
\tvar routes: Array = ws._tab_routes()''')
    walk = replace_once(walk, 'routes.find(spec.route)', 'routes.find(spec.get("start", spec.route))')
    return replace_once(walk, '\tws.route = spec.route', '\tws.route = spec.get("start", spec.route)')


def main():
    rows = catalog("Student", TABS, CONDITIONS, {
        "Eight games": {"tab": "Laro", "include": lambda row: row.get("stage") in GAME_CONDITIONS,
                        "condition": lambda row: GAME_CONDITIONS[row["stage"]]},
    }, {"Student workspace", "Read-aloud fixture"})
    capture(
        "Student", rows, DESKTOP_TABS,
        "Browse Home, Aralin, Laro, Progreso, and Ako in the native student workspace.",
        "Godot screenshots use fictional classroom data. Narration, speech, keyboard insets and offline recovery use local fixtures. Physical Android behavior is unverified.",
        adapt,
    )


if __name__ == "__main__":
    main()
