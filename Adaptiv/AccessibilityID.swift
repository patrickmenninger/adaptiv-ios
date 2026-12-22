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
