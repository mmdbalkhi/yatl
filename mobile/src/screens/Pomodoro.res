// Pomodoro screen — ReScript wrapper around MobilePomodoroView.
// Holds UI state (presets) in ReScript; receives appState + callbacks from App.tsx.

open Types

@react.component
let make = (
  ~appState: AppState.t,
  ~timer: option<focusTimerState>,
  ~defaultMinutes: int=25,
  ~defaultMode: timerMode=Countdown,
  ~onStartTask: (~task: task, ~mode: timerMode, ~targetMinutes: int) => unit,
  ~onToggleRunning: unit => unit,
  ~onChangeMode: (timerMode, int) => unit,
  ~onStopAndLog: (~minutes: int, ~note: string) => unit,
  ~onDiscard: unit => unit,
) => {
  <MobilePomodoroView
    appState
    timer
    defaultMinutes
    defaultMode
    onStartTask
    onToggleRunning
    onChangeMode
    onStopAndLog
    onDiscard
  />
}
