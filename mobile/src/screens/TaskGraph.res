// Task Graph screen — ReScript wrapper around MobileTaskDagView.
// Holds UI state (project filter, show unconnected, selection) in ReScript;
// receives appState + callbacks from App.tsx.

open Types
open RN

@react.component
let make = (
  ~appState: AppState.t,
  ~projectById: Map.t<string, project>,
  ~onAdvanceState: task => unit,
  ~onOpenTask: task => unit,
  ~onOpenRowMenu: task => unit,
  ~onAddDependency: (~predecessorId: string, ~successorId: string, ~lagDays: int) => unit,
  ~onGoToTasks: unit => unit,
) => {
  let (projectFilterId, _setProjectFilterId) = React.useState(() => (None: option<string>))
  let (showUnconnected, _setShowUnconnected) = React.useState(() => true)
  let (selectedTaskId, setSelectedTaskId) = React.useState(() => (None: option<string>))

  // Compute derivationsMap (task blocking info) from appState
  let derivationsMap = Map.make()
  appState.tasks->Array.forEach(t => {
    let blocking = appState.dependencies->Array.filter(d => d.successorId == t.id)
    let isBlocked = Array.length(blocking) > 0
    Map.set(derivationsMap, t.id, {
      taskId: t.id,
      isBlocked,
      isOverdue: false,
      overdueDays: 0,
      earliestEligibleDate: None,
      conflicts: [],
    })
  })

  <View style={style(~flex=1.0, ~backgroundColor=cBg, ())}>
    <MobileTaskDagView
      appState
      derivationsMap
      projectFilterId
      showUnconnected
      selectedTaskId
      onSelectTaskId={v => setSelectedTaskId(_ => v)}
      onAdvanceState
      onOpenTask
      onAddDependency
      onGoToTasks
    />
  </View>
}
