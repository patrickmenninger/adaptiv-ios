/// Identifiers that the UI tests look up. Keep this file free of imports so a test target can include it.
enum AccessibilityID {
    static let signInEmail = "signIn.email"
    static let signInPassword = "signIn.password"
    static let signInButton = "signIn.button"
    static let signInError = "signIn.error"

    static let tabHome = "tab.home"
    static let tabCalendar = "tab.calendar"
    static let tabGoals = "tab.goals"
    static let tabMore = "tab.more"

    /// `name` is the raw value of the More destination, for example `more.history`.
    static func moreRow(_ name: String) -> String { "more.\(name)" }

    static let signOut = "more.signOut"
    static let profileCard = "more.profile"
    static let errorRetry = "error.retry"

    static let activeWorkoutBar = "activeWorkout.bar"
    static let recoveryHero = "home.recovery"
    static let keyNoticeDismiss = "home.keyNotice.dismiss"
    static let reviewRow = "home.review"

    static let reviewError = "review.error"
    static let reviewAdd = "review.add"
    static let reviewReplace = "review.replace"
    static let reviewConfirmReplace = "review.replace.confirm"
    static let reviewDismiss = "review.dismiss"
    static let reviewOpen = "review.open"
    static let reviewClose = "review.close"
    static let reviewBack = "review.back"

    /// `id` is the activity's or the planned workout's id in lower case.
    static func reviewItem(_ id: String) -> String { "review.item.\(id)" }
    static func reviewComplete(_ id: String) -> String { "review.complete.\(id)" }
    static func reviewOption(_ id: String) -> String { "review.option.\(id)" }

    static let linkError = "link.error"
    static let linkWorkout = "link.workout"
    static let linkConfirm = "link.confirm"
    static let linkReject = "link.reject"
    static let linkSubmit = "link.submit"
    static let linkChange = "link.change"
    static let linkUnlink = "link.unlink"
    static let linkUnlinkConfirm = "link.unlink.confirm"
    static let linkUndo = "link.undo"
    static let linkUndoConfirm = "link.undo.confirm"
    static let linkRemoveRejection = "link.removeRejection"
    static let linkRemoveRejectionConfirm = "link.removeRejection.confirm"
    /// `id` is the workout's id in lower case.
    static func linkOption(_ id: String) -> String { "link.option.\(id)" }

    static let historyActivities = "history.activities"
    static let pageOlder = "page.older"
    static let pageNewest = "page.newest"

    /// `id` is the session's or the activity's id in lower case.
    static func historyRow(_ id: String) -> String { "history.row.\(id)" }
    static func activityRow(_ id: String) -> String { "activities.row.\(id)" }

    static let calendarRange = "calendar.range"
    static let calendarPrevious = "calendar.previous"
    static let calendarNext = "calendar.next"
    static let calendarAdd = "calendar.add"
    static let daySheetClose = "calendar.daySheet.close"
    static let daySheetAdd = "calendar.daySheet.add"
    static let daySheetOpenWeek = "calendar.daySheet.openWeek"

    /// `date` is "YYYY-MM-DD".
    static func calendarDay(_ date: String) -> String { "calendar.day.\(date)" }
    static func calendarCell(_ date: String) -> String { "calendar.cell.\(date)" }
    /// `id` is the row's id: a workout's in lower case.
    static func calendarEntry(_ id: String) -> String { "calendar.entry.\(id)" }
    static func calendarReview(_ id: String) -> String { "calendar.review.\(id)" }

    /// `id` is the workout's id in lower case.
    static func todayRow(_ id: String) -> String { "home.today.\(id)" }

    static let exercisesArchived = "exercises.archived"
    static let exercisesAdd = "exercises.add"
    static let exerciseEdit = "exercise.edit"
    static let exerciseArchive = "exercise.archive"
    static let exerciseError = "exercise.error"
    static let exerciseFormName = "exercise.form.name"
    static let exerciseFormEquipment = "exercise.form.equipment"
    static let exerciseFormRest = "exercise.form.rest"
    static let exerciseFormInstructions = "exercise.form.instructions"
    static let exerciseFormSave = "exercise.form.save"
    static let exerciseFormCancel = "exercise.form.cancel"
    static let exerciseFormError = "exercise.form.error"
    static let exerciseFormRestore = "exercise.form.restore"
    static let exerciseFormShowArchived = "exercise.form.showArchived"
    /// `id` is the exercise's id in lower case.
    static func exerciseRow(_ id: String) -> String { "exercises.row.\(id)" }
    /// `id` is the session's id in lower case.
    static func exerciseSession(_ id: String) -> String { "exercise.session.\(id)" }
    /// `group` is a sport, an exercise's id or "exercise"; `line` the effort or kind.
    static func recordLine(_ group: String, _ line: String) -> String { "record.\(group).\(line)" }

    // The finished workout page.

    /// `name` is "workout", "garmin", "insights" or "notes".
    static func finishedTab(_ name: String) -> String { "finished.tab.\(name)" }
    /// `id` is the exercise's id in lower case: a closed exercise, and the name of an open one.
    static func finishedExercise(_ id: String) -> String { "finished.exercise.\(id)" }
    static func finishedExerciseName(_ id: String) -> String { "finished.exerciseName.\(id)" }
    static let finishedPlan = "finished.plan"
    static let finishedActivity = "finished.activity"
    static let finishedActivities = "finished.activities"

    static let workoutMenu = "workout.menu"
    static let workoutStart = "workout.start"
    static let workoutEdit = "workout.edit"
    static let workoutResume = "workout.resume"
    static let workoutStatus = "workout.status"
    static let workoutError = "workout.error"
    static let workoutChart = "workout.chart"
    static let workoutHistory = "workout.history"
    static let workoutLinked = "workout.linked"
    static let workoutTemplate = "workout.template"
    static let workoutGoal = "workout.goal"
    static let workoutReplacing = "workout.replacing"
    static let sheetCancel = "workout.sheet.cancel"
    static let sheetError = "workout.sheet.error"
    static let rescheduleDate = "workout.reschedule.date"
    static let rescheduleReason = "workout.reschedule.reason"
    static let rescheduleSubmit = "workout.reschedule.submit"
    static let skipReason = "workout.skip.reason"
    static let skipSubmit = "workout.skip.submit"
    static let deleteConfirm = "workout.delete.confirm"

    /// `name` is the raw value of the menu action, for example "skip".
    static func workoutAction(_ name: String) -> String { "workout.menu.\(name)" }
    /// `id` is the planned exercise's or the session's id in lower case.
    static func workoutExercise(_ id: String) -> String { "workout.exercise.\(id)" }
    static func workoutSession(_ id: String) -> String { "workout.session.\(id)" }

    static let sessionDiscard = "session.discard"
    static let sessionError = "session.error"
}
