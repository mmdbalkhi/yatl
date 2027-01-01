// Shared UI helpers, calendar/date formatting (Gregorian & Jalali),
// dependency cycle checks, BottomSheet, RescheduleSheet, RowActionSheet, TaskPickerSheet.

open Types
open RN

let normalizeSearch = (s: string): string =>
  String.trim(String.toLowerCase(s))

// Per-title direction detection (DESIGN-TOKENS §8).
// Returns 'rtl' if the text contains Persian/Arabic script characters,
// otherwise 'ltr'. Checks the first strong directional character.
type textDirection = | Ltr | Rtl

let isRtlChar = (c: string): bool =>
  // Arabic: U+0600–U+06FF
  // Persian supplement: U+0750–U+077F
  // Arabic extended-A: U+08A0–U+08FF
  (c >= "؀" && c <= "ۿ") ||
  (c >= "ඌ" && c <= "࿿") ||
  (c >= "۠" && c <= "ӿ")

let detectDirection = (s: string): textDirection => {
  let len = String.length(s)
  let i = ref(0)
  let result = ref(Ltr)
  while i.contents < len && result.contents == Ltr {
    switch String.get(s, i.contents) {
    | Some(c) =>
      if isRtlChar(c) {
        result := Rtl
      }
    | None => ()
    }
    i := i.contents + 1
  }
  result.contents
}

let rtlFlexDir = (dir: textDirection): string =>
  switch dir {
  | Rtl => "row-reverse"
  | Ltr => "row"
  }

let sortedProjects = (appState: AppState.t): array<project> => {
  let copy = appState.projects->Array.copy
  Array.sort(copy, (a, b) => String.compare(a.name, b.name))
  copy
}

type weekStartDay =
  | Saturday
  | Monday
  | Sunday

let weekStartToString = (ws: weekStartDay): string =>
  switch ws {
  | Saturday => "saturday"
  | Monday => "monday"
  | Sunday => "sunday"
  }

let weekStartFromString = (raw: string): weekStartDay =>
  switch String.toLowerCase(String.trim(raw)) {
  | "saturday" => Saturday
  | "sunday" => Sunday
  | _ => Monday
  }

let defaultWeekStartForSystem = (system: calendarSystem): weekStartDay =>
  switch system {
  | Jalali => Saturday
  | Gregorian => Monday
  }

let weekStartLabel = (ws: weekStartDay): string =>
  switch ws {
  | Saturday => "Saturday"
  | Monday => "Monday"
  | Sunday => "Sunday"
  }

// Monday-first index: 0=Mon..6=Sun. Compute offset back to chosen weekStartDay.
let weekdayOffset = (d: dateOnly, ws: weekStartDay): int => {
  let monIdx = DateOnly.weekdayMondayFirst(d)
  switch ws {
  | Monday => monIdx
  | Saturday => mod(monIdx + 2, 7)
  | Sunday => mod(monIdx + 1, 7)
  }
}

let weekStartForDate = (d: dateOnly, ws: weekStartDay): dateOnly =>
  DateOnly.addDays(d, -weekdayOffset(d, ws))

let buildWeekDays = (start: dateOnly): array<dateOnly> =>
  Array.fromInitializer(~length=7, i => DateOnly.addDays(start, i))

let weekdayShortLabels = (ws: weekStartDay): array<string> =>
  switch ws {
  | Saturday => ["Sat", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri"]
  | Sunday => ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  | Monday => ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
  }

let weekdayTwoLetterLabels = (ws: weekStartDay): array<string> =>
  switch ws {
  | Saturday => ["Sa", "Su", "Mo", "Tu", "We", "Th", "Fr"]
  | Sunday => ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
  | Monday => ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
  }

let weekdayOneLetterLabels = (ws: weekStartDay): array<string> =>
  switch ws {
  | Saturday => ["S", "S", "M", "T", "W", "T", "F"]
  | Sunday => ["S", "M", "T", "W", "T", "F", "S"]
  | Monday => ["M", "T", "W", "T", "F", "S", "S"]
  }

let weekdayFullName = (d: dateOnly): string =>
  switch DateOnly.weekdayMondayFirst(d) {
  | 0 => "Monday"
  | 1 => "Tuesday"
  | 2 => "Wednesday"
  | 3 => "Thursday"
  | 4 => "Friday"
  | 5 => "Saturday"
  | _ => "Sunday"
  }

let weekdayShortName = (d: dateOnly): string =>
  switch DateOnly.weekdayMondayFirst(d) {
  | 0 => "Mon"
  | 1 => "Tue"
  | 2 => "Wed"
  | 3 => "Thu"
  | 4 => "Fri"
  | 5 => "Sat"
  | _ => "Sun"
  }

let gregMonthFull = (m: int): string =>
  switch m {
  | 1 => "January"
  | 2 => "February"
  | 3 => "March"
  | 4 => "April"
  | 5 => "May"
  | 6 => "June"
  | 7 => "July"
  | 8 => "August"
  | 9 => "September"
  | 10 => "October"
  | 11 => "November"
  | 12 => "December"
  | _ => ""
  }

let gregMonthShort = (m: int): string =>
  switch m {
  | 1 => "Jan"
  | 2 => "Feb"
  | 3 => "Mar"
  | 4 => "Apr"
  | 5 => "May"
  | 6 => "Jun"
  | 7 => "Jul"
  | 8 => "Aug"
  | 9 => "Sep"
  | 10 => "Oct"
  | 11 => "Nov"
  | 12 => "Dec"
  | _ => ""
  }

let formatMonthTitle = (anchor: dateOnly, system: calendarSystem): string =>
  switch system {
  | Gregorian =>
    `${gregMonthFull(anchor.month)} ${Int.toString(anchor.year)}`
  | Jalali =>
    let j = Jalali.gregorianToJalali(anchor)
    `${Jalali.monthName(j.month)} ${Int.toString(j.year)}`
  }

let formatWeekTitle = (start: dateOnly, system: calendarSystem): string => {
  let endDay = DateOnly.addDays(start, 6)
  switch system {
  | Gregorian =>
    if start.month == endDay.month {
      `${Int.toString(start.day)}–${Int.toString(endDay.day)} ${gregMonthShort(endDay.month)} ${Int.toString(endDay.year)}`
    } else if start.year == endDay.year {
      `${Int.toString(start.day)} ${gregMonthShort(start.month)}–${Int.toString(endDay.day)} ${gregMonthShort(endDay.month)} ${Int.toString(endDay.year)}`
    } else {
      `${Int.toString(start.day)} ${gregMonthShort(start.month)} ${Int.toString(start.year)}–${Int.toString(endDay.day)} ${gregMonthShort(endDay.month)} ${Int.toString(endDay.year)}`
    }
  | Jalali =>
    let js = Jalali.gregorianToJalali(start)
    let je = Jalali.gregorianToJalali(endDay)
    if js.month == je.month {
      `${Int.toString(js.day)}–${Int.toString(je.day)} ${Jalali.monthShortName(je.month)} ${Int.toString(je.year)}`
    } else {
      `${Int.toString(js.day)} ${Jalali.monthShortName(js.month)}–${Int.toString(je.day)} ${Jalali.monthShortName(je.month)} ${Int.toString(je.year)}`
    }
  }
}

let formatDayHeader = (d: dateOnly, system: calendarSystem): string =>
  switch system {
  | Gregorian =>
    `${weekdayFullName(d)} ${Int.toString(d.day)} ${gregMonthShort(d.month)}`
  | Jalali =>
    let j = Jalali.gregorianToJalali(d)
    `${weekdayFullName(d)} ${Int.toString(j.day)} ${Jalali.monthShortName(j.month)}`
  }

let formatShortDate = (d: dateOnly, ~today: dateOnly, ~system: calendarSystem): string =>
  if DateOnly.equals(d, today) {
    "Today"
  } else if DateOnly.equals(d, DateOnly.addDays(today, 1)) {
    "Tomorrow"
  } else {
    switch system {
    | Gregorian => `${Int.toString(d.day)} ${gregMonthShort(d.month)}`
    | Jalali =>
      let j = Jalali.gregorianToJalali(d)
      `${Int.toString(j.day)} ${Jalali.monthShortName(j.month)}`
    }
  }

let formatDetailDate = (d: dateOnly, ~system: calendarSystem): string =>
  switch system {
  | Gregorian =>
    `${weekdayShortName(d)} ${Int.toString(d.day)} ${gregMonthShort(d.month)}`
  | Jalali =>
    let j = Jalali.gregorianToJalali(d)
    `${weekdayShortName(d)} ${Int.toString(j.day)} ${Jalali.monthShortName(j.month)} ${Int.toString(j.year)}`
  }

let dayNumberForSystem = (d: dateOnly, system: calendarSystem): int =>
  switch system {
  | Gregorian => d.day
  | Jalali => Jalali.gregorianToJalali(d).day
  }

let isSameMonthForSystem = (d: dateOnly, anchor: dateOnly, system: calendarSystem): bool =>
  switch system {
  | Gregorian => d.year == anchor.year && d.month == anchor.month
  | Jalali =>
    let jd = Jalali.gregorianToJalali(d)
    let ja = Jalali.gregorianToJalali(anchor)
    jd.year == ja.year && jd.month == ja.month
  }

let buildMonthMatrix = (
  anchor: dateOnly,
  ~system: calendarSystem,
  ~weekStart: weekStartDay,
): array<dateOnly> => {
  let (firstOfMonth, totalDays) = switch system {
  | Gregorian =>
    let f = {year: anchor.year, month: anchor.month, day: 1}
    (f, DateOnly.daysInMonth(anchor.year, anchor.month))
  | Jalali =>
    let j = Jalali.gregorianToJalali(anchor)
    let f = Jalali.jalaliToGregorian(j.year, j.month, 1)
    (f, Jalali.daysInJalaliMonth(j.year, j.month))
  }
  let lead = weekdayOffset(firstOfMonth, weekStart)
  let gridStart = DateOnly.addDays(firstOfMonth, -lead)
  let rawCells = lead + totalDays
  let cellCount = mod(rawCells, 7) == 0 ? rawCells : rawCells + (7 - mod(rawCells, 7))
  Array.fromInitializer(~length=cellCount, i => DateOnly.addDays(gridStart, i))
}

let stepMonthAnchor = (anchor: dateOnly, ~delta: int, ~system: calendarSystem): dateOnly =>
  switch system {
  | Gregorian =>
    let total = anchor.year * 12 + (anchor.month - 1) + delta
    let y = DateOnly.floorDiv(total, 12)
    let r = mod(total, 12)
    let m = (r < 0 ? r + 12 : r) + 1
    let maxD = DateOnly.daysInMonth(y, m)
    {year: y, month: m, day: anchor.day > maxD ? maxD : anchor.day}
  | Jalali =>
    let j = Jalali.gregorianToJalali(anchor)
    let (ny, nm) = Jalali.stepJalaliMonth(j.year, j.month, delta)
    let maxD = Jalali.daysInJalaliMonth(ny, nm)
    Jalali.jalaliToGregorian(ny, nm, j.day > maxD ? maxD : j.day)
  }

// Incomplete prerequisite tasks blocking a given task.
let blockingPrereqs = (taskId: string, appState: AppState.t): array<task> => {
  let taskMap = Map.make()
  appState.tasks->Array.forEach(t => Map.set(taskMap, t.id, t))
  appState.dependencies->Array.filterMap(d =>
    if d.successorId == taskId {
      switch Map.get(taskMap, d.predecessorId) {
      | Some(pred) if Icons.normalizeUiState(pred.status) != Done => Some(pred)
      | _ => None
      }
    } else {
      None
    }
  )
}

let isTaskOverdue = (t: task, ~today: dateOnly): bool =>
  Icons.normalizeUiState(t.status) != Done &&
  switch t.scheduledDate {
  | Some(d) => DateOnly.isBefore(d, today)
  | None => false
  }

// Order within a day per UI-SPEC.md: DOING, TODO, blocked, DONE.
let orderTasksInDay = (
  tasks: array<task>,
  ~derivationsMap: Map.t<string, taskDerivation>,
): array<task> => {
  let rank = (t: task): int => {
    let blocked = Map.get(derivationsMap, t.id)->Option.mapOr(false, d => d.isBlocked)
    switch Icons.normalizeUiState(t.status) {
    | InProgress => blocked ? 2 : 0
    | Done => 3
    | _ => blocked ? 2 : 1
    }
  }
  let copy = Array.copy(tasks)
  copy->Array.sort((a, b) => {
    let rCmp = Int.compare(rank(a), rank(b))
    rCmp != Ordering.equal ? rCmp : Int.compare(a.sortOrder, b.sortOrder)
  })
  copy
}

let wouldCreateCycle = (
  ~tasks: array<task>,
  ~dependencies: array<dependency>,
  ~predecessorId: string,
  ~successorId: string,
): bool => {
  if predecessorId == successorId {
    true
  } else {
    let ids = tasks->Array.map(t => t.id)
    let edges =
      dependencies
      ->Array.map(d => (d.predecessorId, d.successorId))
      ->Array.concat([(predecessorId, successorId)])
    switch Dependency.topologicalSort(ids, edges) {
    | Ok(_) => false
    | Error(_) => true
    }
  }
}

let sheetOptionStyle = style(
  ~paddingVertical=12.0,
  ~paddingHorizontal=8.0,
  ~borderBottomWidth=1.0,
  ~borderBottomColor=cSeparator,
  (),
)

let sheetOptionTextStyle = style(~fontSize=15.0, ~color=cText, ())

module BottomSheet = {
  @react.component
  let make = (
    ~title: option<string>=?,
    ~onClose: unit => unit,
    ~children: React.element,
  ) => {
    <Modal visible=true transparent=true animationType="fade" onRequestClose={onClose}>
      <View
        style={style(
          ~flex=1.0,
          ~justifyContent="flex-end",
          ~backgroundColor="rgba(26,36,48,0.35)",
          (),
        )}
      >
        <TouchableOpacity
          style={style(
            ~position="absolute",
            ~top=0.0,
            ~left=0.0,
            ~right=0.0,
            ~bottom=0.0,
            (),
          )}
          activeOpacity=1.0
          onPress={onClose}
          accessibilityLabel="Close sheet"
        />
        <View
          style={style(
            ~backgroundColor=cSurface,
            ~borderTopLeftRadius=16.0,
            ~borderTopRightRadius=16.0,
            ~padding=16.0,
            ~maxHeight=640.0,
            (),
          )}
        >
          <View
            style={style(
              ~alignSelf="center",
              ~width=36.0,
              ~height=4.0,
              ~borderRadius=2.0,
              ~backgroundColor=cSeparator,
              ~marginBottom=12.0,
              (),
            )}
          />
          {switch title {
          | Some(t) =>
            <Text
              style={style(
                ~fontSize=18.0,
                ~fontWeight="600",
                ~color=cText,
                ~marginBottom=8.0,
                (),
              )}
            >
              {React.string(t)}
            </Text>
          | None => React.null
          }}
          {children}
        </View>
      </View>
    </Modal>
  }
}

module RescheduleSheet = {
  @react.component
  let make = (
    ~today: dateOnly,
    ~currentDate: option<dateOnly>,
    ~onPickDate: option<dateOnly> => unit,
    ~onClose: unit => unit,
  ) => {
    let (showNativeDate, setShowNativeDate) = React.useState(() => false)
    let (pickedStr, setPickedStr) = React.useState(() =>
      currentDate->Option.mapOr(DateOnly.toString(today), DateOnly.toString)
    )

    let pickAndClose = d => {
      onPickDate(Some(d))
      onClose()
    }

    <BottomSheet title="Schedule" onClose>
      <TouchableOpacity style=sheetOptionStyle onPress={() => pickAndClose(today)}>
        <Text style=sheetOptionTextStyle> {React.string("Today")} </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style=sheetOptionStyle
        onPress={() => pickAndClose(DateOnly.addDays(today, 1))}
      >
        <Text style=sheetOptionTextStyle> {React.string("Tomorrow")} </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style=sheetOptionStyle
        onPress={() => pickAndClose(DateOnly.addDays(today, 7))}
      >
        <Text style=sheetOptionTextStyle> {React.string("Next week")} </Text>
      </TouchableOpacity>
      {showNativeDate
        ? <View
            style={style(
              ~flexDirection="row",
              ~gap=8.0,
              ~alignItems="center",
              ~paddingVertical=8.0,
              (),
            )}
          >
            <TextInput
              style={style(
                ~flex=1.0,
                ~borderWidth=1.0,
                ~borderColor=cBorder,
                ~borderRadius=4.0,
                ~paddingHorizontal=10.0,
                ~paddingVertical=8.0,
                ~fontSize=15.0,
                ~color=cText,
                ~backgroundColor=cSurface,
                (),
              )}
              placeholder="YYYY-MM-DD"
              placeholderTextColor=cTextMuted
              value=pickedStr
              onChangeText={v => setPickedStr(_ => v)}
            />
            <TouchableOpacity
              style={style(
                ~backgroundColor=cAccent,
                ~borderRadius=4.0,
                ~paddingHorizontal=14.0,
                ~paddingVertical=10.0,
                (),
              )}
              onPress={() => {
                switch DateOnly.fromString(pickedStr) {
                | Ok(d) => pickAndClose(d)
                | Error(_) => ()
                }
              }}
            >
              <Text style={style(~color=cOnAccent, ~fontWeight="600", ())}>
                {React.string("Set")}
              </Text>
            </TouchableOpacity>
          </View>
        : <TouchableOpacity
            style=sheetOptionStyle
            onPress={() => setShowNativeDate(_ => true)}
          >
            <Text style=sheetOptionTextStyle> {React.string("Pick date")} </Text>
          </TouchableOpacity>}
      {Option.isSome(currentDate)
        ? <TouchableOpacity
            style=sheetOptionStyle
            onPress={() => {
              onPickDate(None)
              onClose()
            }}
          >
            <Text style={style(~fontSize=15.0, ~color=cDanger, ())}>
              {React.string("Remove date")}
            </Text>
          </TouchableOpacity>
        : React.null}
    </BottomSheet>
  }
}

module TaskPickerSheet = {
  @react.component
  let make = (
    ~title: string,
    ~targetTaskId: string,
    ~mode: [#prerequisite | #dependent],
    ~appState: AppState.t,
    ~onPick: string => unit,
    ~onClose: unit => unit,
  ) => {
    let (query, setQuery) = React.useState(() => "")
    let q = normalizeSearch(query)

    let existingIds = Set.make()
    appState.dependencies->Array.forEach(d => {
      switch mode {
      | #prerequisite =>
        if d.successorId == targetTaskId {
          Set.add(existingIds, d.predecessorId)
        }
      | #dependent =>
        if d.predecessorId == targetTaskId {
          Set.add(existingIds, d.successorId)
        }
      }
    })

    let candidates =
      appState.tasks->Array.filter(t => {
        if t.id == targetTaskId || Set.has(existingIds, t.id) {
          false
        } else if String.length(q) == 0 {
          true
        } else {
          String.includes(normalizeSearch(t.title), q)
        }
      })

    <BottomSheet title onClose>
      <TextInput
        style={style(
          ~borderWidth=1.0,
          ~borderColor=cBorder,
          ~borderRadius=4.0,
          ~paddingHorizontal=10.0,
          ~paddingVertical=8.0,
          ~fontSize=15.0,
          ~color=cText,
          ~backgroundColor=cSurface,
          ~marginBottom=8.0,
          (),
        )}
        placeholder="Search tasks..."
        placeholderTextColor=cTextMuted
        autoFocus=true
        value=query
        onChangeText={v => setQuery(_ => v)}
      />
      <ScrollView
        style={style(~maxHeight=360.0, ())}
        keyboardShouldPersistTaps="handled"
      >
        {Array.length(candidates) == 0
          ? <Text
              style={style(
                ~fontSize=14.0,
                ~color=cTextMuted,
                ~paddingVertical=16.0,
                ~paddingHorizontal=8.0,
                (),
              )}
            >
              {React.string("No matching tasks.")}
            </Text>
          : candidates
            ->Array.map(t => {
              let createsLoop = switch mode {
              | #prerequisite =>
                wouldCreateCycle(
                  ~tasks=appState.tasks,
                  ~dependencies=appState.dependencies,
                  ~predecessorId=t.id,
                  ~successorId=targetTaskId,
                )
              | #dependent =>
                wouldCreateCycle(
                  ~tasks=appState.tasks,
                  ~dependencies=appState.dependencies,
                  ~predecessorId=targetTaskId,
                  ~successorId=t.id,
                )
              }
              <TouchableOpacity
                key={t.id}
                style={style(
                  ~paddingVertical=12.0,
                  ~paddingHorizontal=8.0,
                  ~borderBottomWidth=1.0,
                  ~borderBottomColor=cSeparator,
                  ~opacity=createsLoop ? 0.4 : 1.0,
                  (),
                )}
                disabled=createsLoop
                onPress={() => {
                  onPick(t.id)
                  onClose()
                }}
              >
                <View
                  style={style(
                    ~flexDirection="row",
                    ~alignItems="center",
                    ~gap=8.0,
                    (),
                  )}
                >
                  {Icons.stateGlyph(~status=t.status, ~size=16)}
                  <Text
                    style={style(
                      ~flex=1.0,
                      ~fontSize=15.0,
                      ~color=cText,
                      (),
                    )}
                    numberOfLines=1
                  >
                    {React.string(t.title)}
                  </Text>
                </View>
                {createsLoop
                  ? <Text
                      style={style(
                        ~fontSize=12.0,
                        ~color=cDanger,
                        ~marginTop=2.0,
                        (),
                      )}
                    >
                      {React.string("Would create a loop")}
                    </Text>
                  : React.null}
              </TouchableOpacity>
            })
            ->React.array}
      </ScrollView>
    </BottomSheet>
  }
}
