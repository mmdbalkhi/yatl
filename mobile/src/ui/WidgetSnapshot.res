// WidgetSnapshot.res
//
// Produces a small, serializable snapshot for the YATL Android home screen
// widget from Core replay state. The widget renders read-only from this
// snapshot; all writes go through Core via the existing SQLiteBridge pipeline.
//
// No domain logic is duplicated here: scheduling, date conversion and status
// normalization are all delegated to Core modules (Queries, DateOnly,
// Icons). This module only shapes data for remote display.
//
// Contract (JSON-serializable):
//   {
//     date: "YYYY-MM-DD",
//     completedCount: int,
//     totalCount: int,
//     tasks: [{id, title, status, time?, blocked}],
//     themeKey: string,
//   }

open Types
open SyncTypes
open Queries
open Icons
open DateOnly

type taskEntry = {
  id: string,
  title: string,
  status: string,
  time: option<string>,
  blocked: bool,
}

type snapshot = {
  date: string,
  completedCount: int,
  totalCount: int,
  tasks: array<taskEntry>,
  themeKey: string,
}

// --- Status label for display ---

let statusLabel = (status: taskStatus): string =>
  switch status {
  | Inbox => "Inbox"
  | Todo => "TODO"
  | InProgress => "DOING"
  | Done => "DONE"
  | Cancelled => "Cancelled"
  }

// --- Blocked count for a task ---

// Build a task id -> task map for lookups.
let makeTaskMap = (appState: AppState.t): Map.t<string, task> => {
  let m = Map.make()
  appState.tasks->Array.forEach(t => Map.set(m, t.id, t))
  m
}

let blockedCountFor = (taskId: string, appState: AppState.t): int => {
  let blocking = incomingDependencies(appState, ~taskId=taskId)
  let taskMap = makeTaskMap(appState)
  Array.length(
    blocking->Array.filter(d =>
      switch Map.get(taskMap, d.predecessorId) {
      | Some(pred) => normalizeUiState(pred.status) != Done
      | None => false
      }
    ),
  )
}

// Build a task id -> task map for lookups.
let makeTaskMap = (appState: AppState.t): Map.t<string, task> => {
  let m = Map.make()
  appState.tasks->Array.forEach(t => Map.set(m, t.id, t))
  m
}

// --- Build snapshot for today ---
let buildSnapshot = (
  appState: AppState.t,
  themeKey: string,
  ~today: dateOnly,
): snapshot => {
  let taskMap = makeTaskMap(appState)
  let todayTasks = tasksOnDate(appState, ~date=today)

  // Tasks scheduled for today. Order: non-terminal first (DOING/TODO),
  // then terminal (DONE/Cancelled), then by sortOrder.
  let ordered = todayTasks->Array.copy
  ordered->Array.sort((a, b) => {
    let aTerm = isTerminalStatus(a.status) ? 1 : 0
    let bTerm = isTerminalStatus(b.status) ? 1 : 0
    if aTerm != bTerm {
      Int.compare(aTerm, bTerm)
    } else {
      Int.compare(a.sortOrder, b.sortOrder)
    }
  })

  let entries =
    ordered->Array.map(t => {
      let done = normalizeUiState(t.status) == Done
      let blocked = blockedCountFor(t.id, appState) > 0
      {
        id: t.id,
        title: t.title,
        status: statusLabel(t.status),
        time: None,
        blocked,
      }
    })

  // Limit to the next 4 tasks for the large widget.
  let limited = Array.slice(entries, ~start=0, ~end=4)

  let completedCount =
    todayTasks->Array.filter(t => normalizeUiState(t.status) == Done)->Array.length
  let totalCount = Array.length(todayTasks)

  {
    date: toString(today),
    completedCount,
    totalCount,
    tasks: limited,
    themeKey,
  }
}

// --- Empty snapshot (no tasks for today) ---

let emptySnapshot = (themeKey: string, ~today: dateOnly): snapshot => {
  {
    date: toString(today),
    completedCount: 0,
    totalCount: 0,
    tasks: [],
    themeKey,
  }
}

// --- JSON encoding for persistence ---

let encodeSnapshot = (s: snapshot): JSON.t => {
  let tasksArr =
    s.tasks->Array.map(t =>
      JSON.Encode.object(
        Dict.fromArray([
          ("id", JSON.Encode.string(t.id)),
          ("title", JSON.Encode.string(t.title)),
          ("status", JSON.Encode.string(t.status)),
          (
            "time",
            switch t.time {
            | Some(v) => JSON.Encode.string(v)
            | None => JSON.Encode.null
            },
          ),
          ("blocked", JSON.Encode.bool(t.blocked)),
        ]),
      ),
    )
  JSON.Encode.object(
    Dict.fromArray([
      ("date", JSON.Encode.string(s.date)),
      (
        "completedCount",
        JSON.Encode.float(Int.toFloat(s.completedCount)),
      ),
      ("totalCount", JSON.Encode.float(Int.toFloat(s.totalCount))),
      ("tasks", JSON.Encode.array(tasksArr)),
      ("themeKey", JSON.Encode.string(s.themeKey)),
    ]),
  )
}

// --- JSON decoding ---

let decodeTaskEntry = (obj: dict<JSON.t>): option<taskEntry> => {
  let id = Dict.get(obj, "id")->Option.flatMap(JSON.Decode.string)
  let title = Dict.get(obj, "title")->Option.flatMap(JSON.Decode.string)
  let status = Dict.get(obj, "status")->Option.flatMap(JSON.Decode.string)
  let time =
    switch Dict.get(obj, "time") {
    | Some(v) => JSON.Decode.string(v)
    | None => None
    }
  let blocked =
    switch Dict.get(obj, "blocked") {
    | Some(v) =>
      switch JSON.Decode.bool(v) {
      | Some(b) => b
      | None => false
      }
    | None => false
    }
  switch (id, title, status) {
  | (Some(i), Some(t), Some(s)) =>
    Some({id: i, title: t, status: s, time, blocked})
  | _ => None
  }
}

let decodeSnapshot = (json: JSON.t): option<snapshot> => {
  switch json {
  | JSON.Object(obj) =>
    let date = Dict.get(obj, "date")->Option.flatMap(JSON.Decode.string)
    let completedCount =
      switch Dict.get(obj, "completedCount") {
      | Some(v) =>
        switch JSON.Decode.float(v) {
        | Some(n) => Float.toInt(n)
        | None => 0
        }
      | None => 0
      }
    let totalCount =
      switch Dict.get(obj, "totalCount") {
      | Some(v) =>
        switch JSON.Decode.float(v) {
        | Some(n) => Float.toInt(n)
        | None => 0
        }
      | None => 0
      }
    let tasks =
      switch Dict.get(obj, "tasks") {
      | Some(v) =>
        switch JSON.Decode.array(v) {
        | Some(arr) =>
          arr
          ->Array.map((item) =>
            switch item {
            | JSON.Object(obj) => decodeTaskEntry(obj)
            | _ => None
            },
          )
          ->Array.filterMap((x) => x)
        | None => []
        }
      | None => []
      }
    let themeKey =
      switch Dict.get(obj, "themeKey") {
      | Some(v) =>
        switch JSON.Decode.string(v) {
        | Some(k) => k
        | None => "kashi-light"
        }
      | None => "kashi-light"
      }
    switch date {
    | Some(d) =>
      Some({date: d, completedCount, totalCount, tasks, themeKey})
    | None => None
    }
  | _ => None
  }
}
