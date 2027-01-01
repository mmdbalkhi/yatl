// Task Details screen — ReScript wrapper around TaskDetailsView.res.
// Holds UI state (sheets, pickers) in ReScript; receives appState + callbacks from App.tsx.

open Types
open UiShared
open Icons

@react.component
let make = (
  ~task: task,
  ~appState: AppState.t,
  ~projectById: Map.t<string, project>,
  ~calendarSystem: calendarSystem,
  ~onUpdateTitle: string => unit,
  ~onUpdateDescription: string => unit,
  ~onChangeState: taskStatus => unit,
  ~onReschedule: option<dateOnly> => unit,
  ~onChangeProject: option<string> => unit,
  ~onAddDependency: (~predecessorId: string, ~successorId: string, ~lagDays: int) => unit,
  ~onRemoveDependency: string => unit,
  ~onOpenTask: task => unit,
  ~onStartPomodoro: task => unit,
) => {
  let (showDateSheet, setShowDateSheet) = React.useState(() => false)
  let (showProjectSheet, setShowProjectSheet) = React.useState(() => false)
  let (pickerMode, setPickerMode) = React.useState(() => (None: option<[#prerequisite | #dependent]>))

  <TaskDetailsView
    task
    appState
    projectById
    calendarSystem
    onUpdateTitle
    onUpdateDescription
    onChangeState
    onReschedule
    onChangeProject
    onAddDependency
    onRemoveDependency
    onOpenTask
    onStartPomodoro
  />
}
