// React Native icon set, YATL mark, and square state glyphs (TODO / DOING / DONE).
// Pure RN.View / RN.Text primitives (no web <svg>/<path> tags).

open Types

let normalizeUiState = (status: taskStatus): taskStatus =>
  switch status {
  | InProgress => InProgress
  | Done => Done
  | Inbox | Todo | Cancelled => Todo
  }

let nextUiState = (status: taskStatus): taskStatus =>
  switch normalizeUiState(status) {
  | Todo => InProgress
  | InProgress => Done
  | Done => Todo
  | _ => InProgress
  }

let uiStateLabel = (status: taskStatus): string =>
  switch normalizeUiState(status) {
  | Todo => "TODO"
  | InProgress => "DOING"
  | Done => "DONE"
  | _ => "TODO"
  }

let iconText = (label: string, ~size: int=18, ~color: string="#1A2430") =>
  <RN.Text
    style={RN.style(
      ~fontSize=Int.toFloat(size),
      ~color,
      ~textAlign="center",
      (),
    )}
  >
    {React.string(label)}
  </RN.Text>

let yatlMark = (~size: int=24) =>
  <RN.View
    style={RN.style(
      ~width=Int.toFloat(size),
      ~height=Int.toFloat(size),
      ~borderRadius=Int.toFloat(size) /. 2.0,
      ~borderWidth=1.5,
      ~borderColor="#1F527A",
      ~alignItems="center",
      ~justifyContent="center",
      (),
    )}
  >
    {iconText("Y", ~size=size / 2, ~color="#1F527A")}
  </RN.View>

// Custom square state glyph — identical across Calendar, Task List, Graph, and Details.
let stateGlyph = (~status: taskStatus, ~size: int=20) => {
  let s = Int.toFloat(size)
  switch normalizeUiState(status) {
  | Todo =>
    <RN.View
      style={RN.style(
        ~width=s,
        ~height=s,
        ~borderRadius=3.0,
        ~borderWidth=1.5,
        ~borderColor="#64748B",
        (),
      )}
    />
  | InProgress =>
    <RN.View
      style={RN.style(
        ~width=s,
        ~height=s,
        ~borderRadius=3.0,
        ~borderWidth=1.5,
        ~borderColor="#1F527A",
        ~backgroundColor="#DBEAFE",
        ~alignItems="center",
        ~justifyContent="center",
        (),
      )}
    >
      {iconText("•", ~size=size / 2 + 2, ~color="#1F527A")}
    </RN.View>
  | Done =>
    <RN.View
      style={RN.style(
        ~width=s,
        ~height=s,
        ~borderRadius=3.0,
        ~borderWidth=1.5,
        ~borderColor="#15803D",
        ~backgroundColor="#15803D",
        ~alignItems="center",
        ~justifyContent="center",
        (),
      )}
    >
      {iconText("✓", ~size=size / 2 + 2, ~color="#FFFFFF")}
    </RN.View>
  | _ =>
    <RN.View
      style={RN.style(
        ~width=s,
        ~height=s,
        ~borderRadius=3.0,
        ~borderWidth=1.5,
        ~borderColor="#64748B",
        (),
      )}
    />
  }
}

let blockedGlyph = (~size: int=14) =>
  iconText("⏳", ~size, ~color="#B45309")

let calendarIcon = () => iconText("▣", ~size=18)
let tasksIcon = () => iconText("☑", ~size=18)
let graphIcon = () => iconText("◈", ~size=18)
let plusIcon = (~size: int=20) => iconText("+", ~size)
let moreIcon = () => iconText("⋯", ~size=18)
let backIcon = () => iconText("‹", ~size=22)
let searchIcon = () => iconText("⌕", ~size=18)
let chevronLeftIcon = () => iconText("‹", ~size=20)
let chevronRightIcon = () => iconText("›", ~size=20)
let chevronDownIcon = () => iconText("▾", ~size=16)
let closeIcon = (~size: int=18) => iconText("×", ~size)
let checkIcon = (~size: int=18) => iconText("✓", ~size, ~color="#15803D")
