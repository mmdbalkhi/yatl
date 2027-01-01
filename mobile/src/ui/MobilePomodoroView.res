// Pomodoro timer — ReScript port of blueprint PomodoroView.res.
// Full-screen timer (pushed screen, no bottom bar). Timer state keeps running
// after Back via Core focusTimerState.

open Types
open RN

external setInterval: (unit => unit, int) => int = "setInterval"
external clearInterval: int => unit = "clearInterval"

let formatClock = (totalSeconds: int): string => {
  let clamped = totalSeconds < 0 ? 0 : totalSeconds
  let mins = clamped / 60
  let secs = mod(clamped, 60)
  let pad = (n: int) => n < 10 ? `0${Int.toString(n)}` : Int.toString(n)
  `${pad(mins)}:${pad(secs)}`
}

let elapsedMsFor = (timer: focusTimerState, ~nowMs: float): float =>
  switch (timer.running, timer.startedAtMs) {
  | (true, Some(startMs)) =>
    let live = nowMs -. startMs
    timer.accumulatedMs +. (live < 0.0 ? 0.0 : live)
  | _ => timer.accumulatedMs
  }

let remainingLabel = (timer: focusTimerState, ~nowMs: float): string => {
  let elapsedSec = Float.toInt(Math.floor(elapsedMsFor(timer, ~nowMs) /. 1000.0))
  switch timer.mode {
  | Stopwatch => formatClock(elapsedSec)
  | Countdown =>
    let rem = timer.targetMinutes * 60 - elapsedSec
    rem >= 0 ? formatClock(rem) : `+${formatClock(-rem)}`
  }
}

let segBtnStyle = (active: bool) =>
  style(
    ~flex=1.0,
    ~alignItems="center",
    ~justifyContent="center",
    ~paddingVertical=8.0,
    ~backgroundColor=active ? cSelected : "transparent",
    (),
  )

let segTextStyle = (active: bool) =>
  style(
    ~fontSize=13.0,
    ~fontWeight=active ? "600" : "500",
    ~color=active ? cAccent : cTextMuted,
    (),
  )

let primaryBtnStyle = (disabled: bool) =>
  style(
    ~alignItems="center",
    ~paddingHorizontal=18.0,
    ~paddingVertical=12.0,
    ~borderRadius=4.0,
    ~backgroundColor=cAccent,
    ~opacity=disabled ? 0.4 : 1.0,
    (),
  )

let outlineBtnStyle = style(
  ~alignItems="center",
  ~paddingHorizontal=18.0,
  ~paddingVertical=12.0,
  ~borderRadius=4.0,
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  (),
)

let ghostBtnStyle = style(
  ~alignItems="center",
  ~paddingHorizontal=18.0,
  ~paddingVertical=12.0,
  (),
)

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
  let (nowMs, setNowMs) = React.useState(() => Date.now())
  let (selectedTaskId, setSelectedTaskId) = React.useState(() =>
    switch timer {
    | Some(ft) => Some(ft.taskId)
    | None =>
      appState.tasks
      ->Array.find(t => Icons.normalizeUiState(t.status) != Done)
      ->Option.map(t => t.id)
    }
  )
  let (presetMinutes, setPresetMinutes) = React.useState(() => defaultMinutes)
  let (presetMode, setPresetMode) = React.useState(() => defaultMode)

  React.useEffect2(() => {
    if Option.isNone(timer) {
      setPresetMinutes(_ => defaultMinutes)
      setPresetMode(_ => defaultMode)
    }
    None
  }, (defaultMinutes, defaultMode))

  let activeTasks = appState.tasks->Array.filter(t => Icons.normalizeUiState(t.status) != Done)
  let currentTask = switch timer {
  | Some(ft) => appState.tasks->Array.find(t => t.id == ft.taskId)
  | None =>
    switch selectedTaskId->Option.flatMap(id => activeTasks->Array.find(t => t.id == id)) {
    | Some(t) => Some(t)
    | None => activeTasks->Array.get(0)
    }
  }

  let clockText = switch timer {
  | Some(ft) => remainingLabel(ft, ~nowMs)
  | None =>
    switch presetMode {
    | Stopwatch => "00:00"
    | Countdown => formatClock(presetMinutes * 60)
    }
  }

  let activeMode = timer->Option.mapOr(presetMode, ft => ft.mode)
  let activeMinutes = timer->Option.mapOr(presetMinutes, ft => ft.targetMinutes)

  React.useEffect1(() => {
    switch timer {
    | Some(ft) if ft.running =>
      let id = setInterval(() => setNowMs(_ => Date.now()), 1000)
      Some(() => clearInterval(id))
    | _ => None
    }
  }, [timer->Option.mapOr(false, t => t.running)])

  let presets = [15, 25, 45]
  if !(presets->Array.includes(defaultMinutes)) {
    Array.push(presets, defaultMinutes)
    presets->Array.sort(Int.compare)
  }

  <View style={style(~flex=1.0, ~backgroundColor=cBg, ~padding=16.0, ())}>
    <View style={style(~alignItems="center", ~paddingVertical=24.0, ())}>
      <Text
        style={style(
          ~fontSize=56.0,
          ~fontWeight="300",
          ~color=cText,
          ~textAlign="center",
          (),
        )}
      >
        {React.string(clockText)}
      </Text>
    </View>

    <View
      style={style(
        ~flexDirection="row",
        ~borderWidth=1.0,
        ~borderColor=cSeparator,
        ~borderRadius=4.0,
        ~overflow="hidden",
        ~marginBottom=16.0,
        (),
      )}
    >
      {presets
      ->Array.map(mins =>
        <TouchableOpacity
          key={Int.toString(mins)}
          style={segBtnStyle(activeMode == Countdown && activeMinutes == mins)}
          onPress={() => {
            setPresetMode(_ => Countdown)
            setPresetMinutes(_ => mins)
            switch timer {
            | Some(_) => onChangeMode(Countdown, mins)
            | None => ()
            }
          }}
        >
          <Text style={segTextStyle(activeMode == Countdown && activeMinutes == mins)}>
            {React.string(`${Int.toString(mins)}m`)}
          </Text>
        </TouchableOpacity>
      )
      ->React.array}
      <TouchableOpacity
        style={segBtnStyle(activeMode == Stopwatch)}
        onPress={() => {
          setPresetMode(_ => Stopwatch)
          switch timer {
          | Some(_) => onChangeMode(Stopwatch, activeMinutes)
          | None => ()
          }
        }}
      >
        <Text style={segTextStyle(activeMode == Stopwatch)}>
          {React.string("Stopwatch")}
        </Text>
      </TouchableOpacity>
    </View>

    <View style={style(~marginBottom=16.0, ())}>
      <Text
        style={style(
          ~fontSize=13.0,
          ~fontWeight="600",
          ~color=cTextMuted,
          ~marginBottom=6.0,
          (),
        )}
      >
        {React.string("Task")}
      </Text>
      {Array.length(activeTasks) == 0
        ? <Text style={style(~fontSize=14.0, ~color=cTextMuted, ())}>
            {React.string("No active tasks")}
          </Text>
        : <View style={style(~flexDirection="row", ~flexWrap="wrap", ~gap=8.0, ())}>
            {activeTasks
            ->Array.map(t => {
              let selected = selectedTaskId == Some(t.id)
              let locked = Option.isSome(timer)
              <TouchableOpacity
                key={t.id}
                disabled=locked
                style={style(
                  ~paddingHorizontal=10.0,
                  ~paddingVertical=8.0,
                  ~borderWidth=1.0,
                  ~borderColor=selected ? cAccent : cBorder,
                  ~borderRadius=4.0,
                  ~backgroundColor=selected ? cSelected : cSurface,
                  ~opacity=locked ? 0.5 : 1.0,
                  (),
                )}
                onPress={() => setSelectedTaskId(_ => Some(t.id))}
              >
                <Text
                  style={style(
                    ~fontSize=13.0,
                    ~color=selected ? cAccent : cText,
                    (),
                  )}
                  numberOfLines=1
                >
                  {React.string(t.title)}
                </Text>
              </TouchableOpacity>
            })
            ->React.array}
          </View>}
    </View>

    <View style={style(~flexDirection="row", ~flexWrap="wrap", ~gap=8.0, ())}>
      {switch timer {
      | None =>
        let disabled = Option.isNone(currentTask)
        <TouchableOpacity
          style={primaryBtnStyle(disabled)}
          disabled=disabled
          onPress={() => {
            switch currentTask {
            | Some(t) => onStartTask(~task=t, ~mode=presetMode, ~targetMinutes=presetMinutes)
            | None => ()
            }
          }}
        >
          <Text style={style(~fontSize=14.0, ~fontWeight="600", ~color=cOnAccent, ())}>
            {React.string("Start")}
          </Text>
        </TouchableOpacity>
      | Some(ft) =>
        let mins = Math.max(
          1.0,
          Math.round(elapsedMsFor(ft, ~nowMs) /. 60000.0),
        )->Float.toInt
        <View
          style={style(
            ~flexDirection="row",
            ~flexWrap="wrap",
            ~gap=8.0,
            (),
          )}
        >
          <TouchableOpacity style={primaryBtnStyle(false)} onPress={() => onToggleRunning()}>
            <Text style={style(~fontSize=14.0, ~fontWeight="600", ~color=cOnAccent, ())}>
              {React.string(ft.running ? "Pause" : "Resume")}
            </Text>
          </TouchableOpacity>
          <TouchableOpacity
            style=outlineBtnStyle
            onPress={() => onStopAndLog(~minutes=mins, ~note="Pomodoro session")}
          >
            <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())}>
              {React.string("Stop & Log")}
            </Text>
          </TouchableOpacity>
          <TouchableOpacity style=ghostBtnStyle onPress={() => onDiscard()}>
            <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cTextMuted, ())}>
              {React.string("Discard")}
            </Text>
          </TouchableOpacity>
        </View>
      }}
    </View>
  </View>
}
