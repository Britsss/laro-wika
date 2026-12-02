"""Capture the current Teacher’s Desk with the scene studio’s local fixture."""
from studio_gallery import capture, catalog

DESKTOP_TABS = {"teacher-home", "classes", "teacher-lessons", "reports", "teacher-profile"}
TABS = {
    "Home": "teacher-home onboarding teacher-loading teacher-retry class-no-students class-no-lessons class-all-published archived-home",
    "Klase": "classes classes-other-active classes-archived classes-archived-populated classes-search-empty classes-loading class-create class-create-invalid class-hub roster roster-empty roster-search roster-pending student-account student-inactive student-restore-confirm reset-confirm deactivate-confirm class-settings archive-confirm archived-hub restore-confirm account-create account-review account-pending credentials handoff-confirm account-history invalid-account lifecycle-pending",
    "Aralin": "teacher-lessons lesson-loading lesson-filter lesson-incomplete lesson-search-empty lesson-no-class lesson-detail lesson-expanded published-detail editor editor-new editor-page editor-word legacy-editor preview preview-no-pages teacher-games game-archived standalone-editor publish publish-approved publication-done archived-library unsaved signout-unsaved remove-game teacher-game-preview game-preview-play game-preview-feedback game-preview-result",
    "Ulat": "reports reports-empty report-assessment report-practice report-filter report-detail report-mode report-student report-ungraded-empty report-date-filters report-date-invalid report-date-reversed report-dates-applied report-topic-applied report-topic-empty report-topic-weak report-topic-strong report-loading report-no-class",
    "Profile": "teacher-profile teacher-profile-no-classes guide teacher-motion teacher-signout",
}
CONDITIONS = {
    "Empty": "classes-archived classes-search-empty roster-empty lesson-search-empty lesson-no-class preview-no-pages reports-empty report-ungraded-empty report-no-class report-topic-empty class-no-students class-no-lessons teacher-profile-no-classes",
    "Loading": "teacher-loading classes-loading lesson-loading report-loading",
    "Validation": "class-create-invalid invalid-account report-date-invalid report-date-reversed lesson-incomplete",
    "Confirmation": "student-restore-confirm reset-confirm deactivate-confirm archive-confirm restore-confirm handoff-confirm unsaved signout-unsaved remove-game teacher-signout",
    "Recovery": "teacher-retry account-pending account-history lifecycle-pending",
    "Filter": "roster-search lesson-filter report-filter report-mode report-student report-date-filters report-dates-applied report-topic-applied",
    "Archived": "archived-home archived-hub archived-library classes-archived-populated game-archived",
    "Success": "credentials publication-done class-all-published game-preview-result",
    "Preview": "preview teacher-game-preview game-preview-play game-preview-feedback",
    "Editor": "editor editor-new editor-page editor-word legacy-editor standalone-editor publish publish-approved",
}


def main():
    rows = catalog("Teacher", TABS, CONDITIONS, {
        "Activity editors": {"tab": "Aralin", "include": lambda row: True, "condition": lambda row: "Editor"},
    }, {"Teacher workspace"})
    capture(
        "Teacher", rows, DESKTOP_TABS,
        "Browse Home, Klase, Aralin, Ulat, and Profile in the native Teacher’s Desk.",
        "Godot screenshots with fictional classroom data. Interrupted requests and unusual account states are simulated locally.",
    )


if __name__ == "__main__":
    main()
