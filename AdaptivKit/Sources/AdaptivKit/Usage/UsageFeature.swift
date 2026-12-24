/// The features whose use is counted: the names of the server's list (adaptiv `src/domain/usage/features.ts`).
/// The server ignores a name it does not know, so a new one goes there first.
public enum UsageFeature: String, CaseIterable, Codable, Sendable {
    // Screens
    case home
    case recovery
    case calendarWeek = "calendar.week"
    case calendarMonth = "calendar.month"
    case calendarDay = "calendar.day"
    case calendarConsistency = "calendar.consistency"
    case workouts
    case exercises
    case exercise
    case workoutPlanned = "workout.planned"
    case workoutCreate = "workout.create"
    case workoutEdit = "workout.edit"
    case template
    case sessionStrength = "session.strength"
    case sessionCardio = "session.cardio"
    case finishedWorkout = "finished.workout"
    case finishedGarmin = "finished.garmin"
    case finishedInsights = "finished.insights"
    case finishedNotes = "finished.notes"
    case goal
    case goals
    case goalEdit = "goal.edit"
    case goalPlanRequest = "goal.plan.request"
    case goalPlanReview = "goal.plan.review"
    case history
    case activities
    case activity
    case records
    case coach
    case coachReview = "coach.review"
    case coachReviews = "coach.reviews"
    case coachMemory = "coach.memory"
    case coachProposal = "coach.proposal"
    case settings
    case settingsYou = "settings.you"
    case settingsUnits = "settings.units"
    case settingsNumbers = "settings.numbers"
    case settingsCoach = "settings.coach"
    case settingsNotifications = "settings.notifications"
    case settingsAppearance = "settings.appearance"
    case weight
    case integrations
    case export
    case widgets
    case usage
    // While logging
    case logAddExercise = "log.add.exercise"
    case logReplaceExercise = "log.replace.exercise"
    case logRemoveExercise = "log.remove.exercise"
    case logRemoveSet = "log.remove.set"
    case logAddSet = "log.add.set"
    case logReorder = "log.reorder"
    case logSuperset = "log.superset"
    case logNoteChange = "log.note.change"
    case logUndo = "log.undo"
    case logPause = "log.pause"
    case logEndEarly = "log.end.early"
    case logNotes = "log.notes"
    case logRestAdjust = "log.rest.adjust"
    case logRestSkip = "log.rest.skip"
    case logMinimise = "log.minimise"
    case cardioEditStep = "cardio.edit.step"
    case cardioBack = "cardio.back"
    case cardioSwimCounter = "cardio.swim.counter"
    case cardioChooseExercise = "cardio.choose.exercise"
    // Lock Screen, Dynamic Island, widgets and notifications
    case liveLogSet = "live.log.set"
    case liveRestAdd = "live.rest.add"
    case liveRestSkip = "live.rest.skip"
    case liveNextStep = "live.next.step"
    case liveOpen = "live.open"
    case widgetOpen = "widget.open"
    case weighinOpen = "weighin.open"
    // Other
    case recordsShown = "records.shown"
    case finishedCopy = "finished.copy"
    case finishedSaveTemplate = "finished.save.template"
    case finishedEditTime = "finished.edit.time"
    case garminReview = "garmin.review"
    case weekStartAdhoc = "week.start.adhoc"
}
