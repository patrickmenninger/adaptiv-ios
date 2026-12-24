/// Identifiers that the UI tests look up. Keep this file free of imports so a test target can include it.
enum AccessibilityID {
    static let signInEmail = "signIn.email"
    static let signInPassword = "signIn.password"
    static let signInButton = "signIn.button"
    static let signInError = "signIn.error"

    static let homeNotices = "home.notices"
    static let homeGoal = "home.goal"
    static let tabHome = "tab.home"
    static let tabCalendar = "tab.calendar"
    static let tabWorkouts = "tab.workouts"
    static let tabSettings = "tab.settings"

    /// `name` is the raw value of the More destination, for example `more.history`.
    static func moreRow(_ name: String) -> String { "more.\(name)" }

    static let signOut = "more.signOut"
    static let errorRetry = "error.retry"

    static let widgetPreview = "widgets.preview"
    static let widgetSteps = "widgets.steps"

    static let settingsTheme = "settings.theme"
    static let settingsName = "settings.name"
    static let settingsTimezone = "settings.timezone"
    static let settingsDeviceTimezone = "settings.timezone.device"
    static let settingsWeekStart = "settings.weekStart"
    static let settingsWeightUnit = "settings.weightUnit"
    static let settingsDistanceUnit = "settings.distanceUnit"
    static let settingsPaceUnit = "settings.paceUnit"
    static let settingsMaxHr = "settings.maxHr"
    static let settingsFtp = "settings.ftp"
    static let settingsCss = "settings.css"
    static let settingsPace = "settings.thresholdPace"
    static let settingsSave = "settings.save"
    static let settingsClear = "settings.clear"
    static let restTimerRow = "settings.restTimer"
    static let coachAccess = "settings.coach.access"
    static let settingsStatus = "settings.status"
    static let settingsError = "settings.error"
    static let settingsReload = "settings.reload"
    static let settingsWeight = "settings.weight"
    static let weightLatest = "weight.latest"
    static let weightUpdated = "weight.updated"
    /// `kind` is a `CoachSwitchKind`'s raw value.
    static func coachSwitch(_ kind: String) -> String { "settings.coach.\(kind)" }
    static func coachNote(_ kind: String) -> String { "settings.coach.note.\(kind)" }
    static let coachConfirm = "settings.coach.confirm"
    static let coachCancel = "settings.coach.cancel"
    static let coachTokenLabel = "settings.token.label"
    static func coachTokenScope(_ scope: String) -> String { "settings.token.scope.\(scope)" }
    static let coachTokenCreate = "settings.token.create"
    static let coachTokenMessage = "settings.token.message"
    static let coachTokenValue = "settings.token.value"
    static let coachTokenCopy = "settings.token.copy"
    static let coachTokenDismiss = "settings.token.dismiss"
    /// `id` is the token's id in lower case.
    static func coachTokenRevoke(_ id: String) -> String { "settings.token.revoke.\(id)" }
    static let weighInToggle = "weighIn.toggle"
    static let weighInDay = "weighIn.day"
    static let weighInTime = "weighIn.time"
    static let weighInBlocked = "weighIn.blocked"
    static let weighInOpenSettings = "weighIn.openSettings"
    static let weighInError = "weighIn.error"
    static let timezoneCancel = "timezone.cancel"
    static func timezoneRow(_ name: String) -> String { "timezone.row.\(name)" }

    static let integrationsSync = "integrations.sync"
    static let integrationsSyncMessage = "integrations.sync.message"
    static let integrationsKeyDate = "integrations.key.date"
    static let integrationsKeySet = "integrations.key.set"
    static let integrationsKeyClear = "integrations.key.clear"
    static let integrationsKeySave = "integrations.key.save"
    static let integrationsKeyMessage = "integrations.key.message"
    /// `key` is the dataset's.
    static func exportRow(_ key: String) -> String { "export.row.\(key)" }
    static func exportProblem(_ key: String) -> String { "export.problem.\(key)" }
    static func exportRetry(_ key: String) -> String { "export.retry.\(key)" }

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
    static let calendarTitle = "calendar.title"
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
    static let finishedMenu = "finished.menu"
    /// `name` is "editTime", "copy" or "template".
    static func finishedAction(_ name: String) -> String { "finished.menu.\(name)" }
    static let finishedNotesStatus = "finished.notes.status"
    static let finishedNotesRetry = "finished.notes.retry"
    static let editTimeStart = "finished.editTime.start"
    static let editTimeDuration = "finished.editTime.duration"
    static let editTimeReason = "finished.editTime.reason"
    static let editTimeSave = "finished.editTime.save"
    static let copyConfirm = "finished.copy.confirm"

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

    /// `name` is the raw value of the workout type, for example "strength".
    static func newWorkoutType(_ name: String) -> String { "newWorkout.\(name)" }

    static let builderBack = "builder.back"
    static let builderTitle = "builder.title"
    static let builderDuration = "builder.duration"
    static let builderInstructions = "builder.instructions"
    static let builderReason = "builder.reason"
    static let builderDays = "builder.days"
    static let builderSingleDay = "builder.singleDay"
    static let builderAddExercise = "builder.addExercise"
    static let builderSave = "builder.save"
    static let builderError = "builder.error"
    static let builderReload = "builder.reload"
    static let restDone = "builder.rest.done"

    static let builderSport = "builder.sport"
    static let builderTotal = "builder.total"
    static let builderPreview = "builder.preview"
    static let builderAddStep = "builder.addStep"
    static let builderAddRepeat = "builder.addRepeat"
    /// `step` is its place from 1, for a repeat's step "2.1". `field` names a part of its card.
    static func builderStep(_ step: String, _ field: String) -> String { "builder.step.\(step).\(field)" }

    /// `date` is "YYYY-MM-DD".
    static func builderDay(_ date: String) -> String { "builder.day.\(date)" }
    /// `exercise` is its place from 1.
    static func builderExercise(_ exercise: Int) -> String { "builder.exercise.\(exercise)" }
    static func builderRest(_ exercise: Int) -> String { "builder.exercise.\(exercise).rest" }
    static func builderMenu(_ exercise: Int) -> String { "builder.exercise.\(exercise).menu" }
    static func builderNotes(_ exercise: Int) -> String { "builder.exercise.\(exercise).notes" }
    static func builderAddSet(_ exercise: Int) -> String { "builder.exercise.\(exercise).addSet" }
    /// `field` is "weight", "reps", "max", "rpe" or "delete".
    static func builderSet(_ exercise: Int, _ set: Int, _ field: String) -> String {
        "builder.exercise.\(exercise).set.\(set).\(field)"
    }

    static let pickerSearch = "picker.search"
    static let pickerClose = "picker.close"
    static let pickerAdd = "picker.add"
    static let pickerError = "picker.error"
    static let pickerRetry = "picker.retry"
    /// `name` is the exercise's name.
    static func pickerRow(_ name: String) -> String { "picker.row.\(name)" }

    static let startWorkout = "start.button"
    static let startRunning = "start.running"
    static let startClose = "start.close"
    static let startEmpty = "builder.startEmpty"
    static let startAsExtra = "builder.replace.none"
    /// `id` is the planned workout's id in lower case.
    static func startReplace(_ id: String) -> String { "builder.replace.\(id)" }

    static let templateNew = "templates.new"
    static let templateShowArchived = "templates.showArchived"
    /// `id` is the general workout's id in lower case.
    static func templateRow(_ id: String) -> String { "templates.row.\(id)" }
    static let templateMenu = "template.menu"
    static let templateStart = "template.start"
    static let templateAssign = "template.assign"
    static let templateRestore = "template.restore"
    static let templateError = "template.error"
    static let templateAdded = "template.added"
    static let templateViewCalendar = "template.viewCalendar"
    static let templateOlder = "template.older"
    static let templateNewest = "template.newest"

    static let assignSubmit = "assign.submit"
    static let assignBack = "assign.back"
    static let assignError = "assign.error"
    /// `date` is "YYYY-MM-DD".
    static func assignExtra(_ date: String) -> String { "assign.extra.\(date)" }
    /// `id` is the planned workout's id in lower case.
    static func assignReplace(_ id: String) -> String { "assign.replace.\(id)" }

    static let goalNew = "goals.new"
    static let goalsClosed = "goals.closed"
    /// `id` is the goal's id in lower case.
    static func goalRow(_ id: String) -> String { "goals.row.\(id)" }
    static let goalEdit = "goal.edit"
    static let goalMakePrimary = "goal.makePrimary"
    static let goalNotice = "goal.notice"
    /// `name` is the status to change to, for example "paused".
    static func goalStatus(_ name: String) -> String { "goal.status.\(name)" }

    static let goalFormName = "goal.form.name"
    static let goalFormType = "goal.form.type"
    static let goalFormPriority = "goal.form.priority"
    static let goalFormDistance = "goal.form.distance"
    static let goalFormFinishTime = "goal.form.finishTime"
    static let goalFormSave = "goal.form.save"
    static let goalFormError = "goal.form.error"
    static let goalFormReload = "goal.form.reload"

    static let milestoneAdd = "milestone.add"
    static let milestoneName = "milestone.name"
    static let milestoneSave = "milestone.save"
    static let milestoneCancel = "milestone.cancel"
    static let milestoneError = "milestone.error"
    /// `id` is the milestone's id in lower case.
    static func milestoneEdit(_ id: String) -> String { "milestone.edit.\(id)" }
    static func milestoneDelete(_ id: String) -> String { "milestone.delete.\(id)" }

    static let planStart = "plan.start"
    static let planReview = "plan.review"
    static let planRetry = "plan.retry"
    static let planCancelRequest = "plan.cancelRequest"
    static let planOverview = "plan.overview"
    static let planCancel = "plan.cancel"
    static let planCancelReason = "plan.cancel.reason"
    static let planCancelConfirm = "plan.cancel.confirm"
    static let planCancelKeep = "plan.cancel.keep"
    static let planCancelError = "plan.cancel.error"
    static let planNew = "plan.new"
    static let planNext = "plan.form.next"
    static let planBack = "plan.form.back"
    static let planSend = "plan.form.send"
    static let planError = "plan.form.error"
    /// `id` is the question's id.
    static func planField(_ id: String) -> String { "plan.form.\(id)" }
    static func planOption(_ id: String, _ value: String) -> String { "plan.form.\(id).\(value)" }

    static let planReviewAccept = "plan.review.accept"
    static let planReviewError = "plan.review.error"
    static let planReviewNotice = "plan.review.notice"
    static let planReviewStale = "plan.review.stale"
    static let planFeedback = "plan.review.feedback"
    static let planRequestChanges = "plan.review.requestChanges"
    static let planNote = "plan.review.note"
    static let planReject = "plan.review.reject"
    /// `index` is the milestone's place in the plan.
    static func planMilestone(_ index: Int) -> String { "plan.review.milestone.\(index)" }
    /// `id` is the planned workout's id in lower case.
    static func planConflict(_ id: String, replace: Bool) -> String {
        "plan.review.conflict.\(id).\(replace ? "replace" : "keep")"
    }
    /// `start` is the week's first day.
    static func planWeek(_ start: String) -> String { "plan.review.week.\(start)" }

    static let homeCoachPending = "home.coachPending"
    static let coachStatusLink = "coach.status.link"
    static let coachFullReport = "coach.fullReport"
    static let coachOlderReviews = "coach.olderReviews"
    static let coachMemoryLink = "coach.memoryLink"
    /// `id` is the proposal's or the review's id in lower case.
    static func coachProposal(_ id: String) -> String { "coach.proposal.\(id)" }
    static let coachDone = "coach.done"
    static let coachDoneWorkout = "coach.done.workout"
    static let proposalApprove = "proposal.approve"
    static let proposalReject = "proposal.reject"
    static let proposalNote = "proposal.note"
    static let proposalBlocked = "proposal.blocked"
    static let proposalError = "proposal.error"
    static func coachReview(_ id: String) -> String { "coach.review.\(id)" }
    static let coachMemoryNotice = "coach.memory.notice"
    static let coachMemoryError = "coach.memory.error"
    static let coachMemoryRetired = "coach.memory.retired"
    /// `id` is the note's id in lower case.
    static func coachMemoryDelete(_ id: String) -> String { "coach.memory.delete.\(id)" }
    static func coachMemoryConfirm(_ id: String) -> String { "coach.memory.confirm.\(id)" }
    static func coachMemoryKeep(_ id: String) -> String { "coach.memory.keep.\(id)" }

    static let sessionDiscard = "session.discard"
    static let sessionError = "session.error"

    // The strength logger. `exercise` and `set` are places from 1; `field` is "weight", "reps", "rpe",
    // "check", "previous", "error", "remove" or "removed", with "undo" for a removed set.
    static let loggerPause = "logger.pause"
    static let loggerExercises = "logger.exercises"
    static let loggerVolume = "logger.volume"
    static let loggerOptions = "logger.options"
    static let loggerElsewhere = "logger.elsewhere"
    static let loggerOffline = "logger.offline"
    static let loggerSaveFailed = "logger.saveFailed"
    static let loggerStartNewLog = "logger.startNewLog"
    static let loggerSessionNotes = "logger.sessionNotes"
    static let loggerFinish = "logger.finish"
    static let loggerConfirmFinish = "logger.confirmFinish"
    static let loggerKeepGoing = "logger.keepGoing"
    static let loggerEndEarly = "logger.endEarly"
    static let loggerReason = "logger.reason"
    static let loggerEndConfirm = "logger.endConfirm"
    static func loggerRest(_ exercise: Int) -> String { "logger.exercise.\(exercise).rest" }
    static let loggerRestAfterRound = "logger.restAfterRound"
    static let restBar = "rest.bar"
    static let restLabel = "rest.label"
    static let restTime = "rest.time"
    static let restSubtract = "rest.subtract"
    static let restAdd = "rest.add"
    static let restSkip = "rest.skip"
    static let restNote = "rest.note"
    static func gallerySample(_ name: String) -> String { "gallery.\(name)" }
    /// A closed exercise.
    static func loggerClosed(_ exercise: Int) -> String { "logger.closed.\(exercise)" }
    /// The name of an open one.
    static func loggerName(_ exercise: Int) -> String { "logger.exercise.\(exercise)" }
    static func loggerNotes(_ exercise: Int) -> String { "logger.exercise.\(exercise).notes" }
    static func loggerAddSet(_ exercise: Int) -> String { "logger.exercise.\(exercise).addSet" }
    static func loggerSet(_ exercise: Int, _ set: Int, _ field: String) -> String {
        "logger.exercise.\(exercise).set.\(set).\(field)"
    }
    /// `field` is "feeling", "fatigue", "rpe" or "pain".
    static func loggerRating(_ field: String, _ value: Int) -> String { "logger.rating.\(field).\(value)" }

    // Changing the workout. `change` is a place in "Changes from the plan", from 1.
    static let loggerAddExercise = "logger.addExercise"
    static func loggerMenu(_ exercise: Int) -> String { "logger.exercise.\(exercise).menu" }
    static func loggerReplaces(_ exercise: Int) -> String { "logger.exercise.\(exercise).replaces" }
    /// The line of a removed or replaced exercise, which also shows and hides its sets.
    static func loggerRemoved(_ exercise: Int) -> String { "logger.exercise.\(exercise).removed" }
    static func loggerUndo(_ exercise: Int) -> String { "logger.exercise.\(exercise).undo" }
    static let loggerFormReason = "logger.form.reason"
    static let loggerFormError = "logger.form.error"
    static let loggerFormConfirm = "logger.form.confirm"
    static let loggerFormCancel = "logger.form.cancel"
    static func loggerSupersetPick(_ exercise: Int) -> String { "logger.superset.pick.\(exercise)" }
    static let loggerSupersetSave = "logger.superset.save"
    static let loggerReorderDone = "logger.reorder.done"
    static func loggerReorderName(_ exercise: Int) -> String { "logger.reorder.\(exercise).name" }
    static func loggerMoveUp(_ exercise: Int) -> String { "logger.reorder.\(exercise).up" }
    static func loggerMoveDown(_ exercise: Int) -> String { "logger.reorder.\(exercise).down" }
    static let loggerNoteKind = "logger.note.kind"
    static let loggerNoteExercise = "logger.note.exercise"
    static let loggerNoteText = "logger.note.text"
    static let loggerNoteError = "logger.note.error"
    static let loggerNoteSave = "logger.note.save"
    static func loggerChange(_ change: Int) -> String { "logger.change.\(change)" }
    static func loggerChangeDelete(_ change: Int) -> String { "logger.change.\(change).delete" }

    // The cardio session. The finish panel, the menu and the changes use the logger's ids, and the step
    // editor the builder's.
    static let cardioElapsed = "cardio.elapsed"
    static let cardioStep = "cardio.step"
    static let cardioRep = "cardio.rep"
    static let cardioSwum = "cardio.swum"
    static let cardioPlanned = "cardio.planned"
    static let cardioNowTitle = "cardio.now.title"
    static let cardioNowPlace = "cardio.now.place"
    static let cardioTimer = "cardio.now.timer"
    static let cardioZones = "cardio.zones"
    static let cardioTargetPower = "cardio.target.power"
    static let cardioTargetCadence = "cardio.target.cadence"
    static let cardioTargetPace = "cardio.target.pace"
    static let cardioBack = "cardio.back"
    static let cardioNext = "cardio.next"
    static let cardioStepsToggle = "cardio.steps.toggle"
    static let cardioNote = "cardio.note"
    static let cardioEdit = "cardio.edit"
    static let cardioEditCancel = "cardio.edit.cancel"
    static let cardioEditSave = "cardio.edit.save"
    static let cardioEditReason = "cardio.edit.reason"
    static let cardioEditConfirm = "cardio.edit.confirm"
    static let cardioEditError = "cardio.edit.error"
    static let cardioAddLength = "cardio.swim.add"
    static let cardioRemoveLength = "cardio.swim.remove"
    static let cardioUseDistance = "cardio.swim.use"
    static let cardioSwimDistance = "cardio.swim.distance"
    static func cardioPool(_ pool: String) -> String { "cardio.swim.pool.\(pool)" }
    static let cardioResultsToggle = "cardio.results.toggle"
    /// `field` is "duration", "distance", "avgHr", "maxHr", "avgPower", "avgCadence", "elevation" or "notes".
    static func cardioResult(_ field: String) -> String { "cardio.results.\(field)" }
    static let cardioSaveResults = "cardio.results.save"
    static let cardioResultsStatus = "cardio.results.status"
    static let cardioNoteToggle = "cardio.note.toggle"
    /// A row of the step list, by its place from 1.
    static func cardioRow(_ place: Int) -> String { "cardio.row.\(place)" }

    static let leftoverNotice = "leftover.notice"
    static let leftoverRemove = "leftover.remove"
}
