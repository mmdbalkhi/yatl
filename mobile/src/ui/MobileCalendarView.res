// Calendar — Task Grid (Day / Week / Month).
// Day cells and columns hold tasks directly; no agenda list beneath the grid.

open Types
open RN

type calendarMode =
  | DayMode
  | WeekMode
  | MonthMode

let calendarModeToString = (m: calendarMode): string =>
  switch m {
  | DayMode => "day"
  | WeekMode => "week"
  | MonthMode => "month"
  }

let calendarModeFromString = (raw: string): calendarMode =>
  switch String.toLowerCase(String.trim(raw)) {
  | "day" => DayMode
  | "month" => MonthMode
  | _ => WeekMode
  }

let calendarModeLabel = (m: calendarMode): string =>
  switch m {
  | DayMode => "Day"
  | WeekMode => "Week"
  | MonthMode => "Month"
  }

let iconBtnStyle = style(
  ~width=40.0,
  ~height=40.0,
  ~alignItems="center",
  ~justifyContent="center",
  (),
)

let periodTitleStyle = style(
  ~flex=1.0,
  ~alignItems="center",
  ~justifyContent="center",
  ~paddingVertical=8.0,
  (),
)

let addBtnStyle = style(
  ~width=22.0,
  ~height=22.0,
  ~alignItems="center",
  ~justifyContent="center",
  (),
)

let emptyBoxStyle = style(
  ~alignItems="center",
  ~justifyContent="center",
  ~paddingVertical=40.0,
  (),
)

let primaryBtnStyle = style(
  ~backgroundColor=cAccent,
  ~borderRadius=4.0,
  ~paddingHorizontal=16.0,
  ~paddingVertical=10.0,
  (),
)

let primaryBtnTextStyle = style(~fontSize=14.0, ~fontWeight="600", ~color=cOnAccent, ())

let outlineBtnStyle = style(
  ~flexDirection="row",
  ~alignItems="center",
  ~gap=6.0,
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~paddingHorizontal=16.0,
  ~paddingVertical=10.0,
  (),
)

let outlineBtnTextStyle = style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())

let metaRowStyle = style(
  ~flexDirection="row",
  ~flexWrap="wrap",
  ~alignItems="center",
  ~gap=4.0,
  ~marginTop=2.0,
  (),
)

let metaTextStyle = style(~fontSize=12.0, ~color=cTextMuted, ())

@react.component
let make = (
  ~appState: AppState.t,
  ~derivationsMap: Map.t<string, taskDerivation>,
  ~projectById: Map.t<string, project>,
  ~calendarSystem: calendarSystem,
  ~weekStart: UiShared.weekStartDay,
  ~mode: calendarMode,
  ~selectedDate: dateOnly,
  ~onSelectDate: dateOnly => unit,
  ~onOpenDayFromMonth: dateOnly => unit,
  ~onAdvanceState: task => unit,
  ~onOpenTask: task => unit,
  ~onOpenRowMenu: task => unit,
  ~onCreateOnDate: dateOnly => unit,
) => {
  let (showJumpPicker, setShowJumpPicker) = React.useState(() => false)
  let (jumpStr, setJumpStr) = React.useState(() => DateOnly.toString(selectedDate))

  // Group scheduled tasks by DateOnly key.
  let tasksByDate = React.useMemo2(() => {
    let map: Map.t<string, array<task>> = Map.make()
    appState.tasks->Array.forEach(t => {
      switch t.scheduledDate {
      | Some(d) =>
        let k = DateOnly.toString(d)
        let bucket = switch Map.get(map, k) {
        | Some(arr) => arr
        | None =>
          let arr = []
          Map.set(map, k, arr)
          arr
        }
        Array.push(bucket, t)
      | None => ()
      }
    })
    let ordered: Map.t<string, array<task>> = Map.make()
    map->Map.forEachWithKey((arr, k) => {
      Map.set(ordered, k, UiShared.orderTasksInDay(arr, ~derivationsMap))
    })
    ordered
  }, (appState.tasks, derivationsMap))

  let currentWeekStart = UiShared.weekStartForDate(selectedDate, weekStart)
  let weekDays = UiShared.buildWeekDays(currentWeekStart)

  let stepPeriod = (delta: int) => {
    switch mode {
    | DayMode => onSelectDate(DateOnly.addDays(selectedDate, delta))
    | WeekMode => onSelectDate(DateOnly.addDays(selectedDate, delta * 7))
    | MonthMode => onSelectDate(UiShared.stepMonthAnchor(selectedDate, ~delta, ~system=calendarSystem))
    }
  }

  let periodTitle = switch mode {
  | DayMode => UiShared.formatDayHeader(selectedDate, calendarSystem)
  | WeekMode => UiShared.formatWeekTitle(currentWeekStart, calendarSystem)
  | MonthMode => UiShared.formatMonthTitle(selectedDate, calendarSystem)
  }

  let renderMonthView = () => {
    let cells = UiShared.buildMonthMatrix(selectedDate, ~system=calendarSystem, ~weekStart)
    let wdLabels = UiShared.weekdayTwoLetterLabels(weekStart)
    let rowCount = Array.length(cells) / 7

    <ScrollView
      style={style(~flex=1.0, ())}
      contentContainerStyle={style(~paddingBottom=24.0, ())}
    >
      <View
        style={style(
          ~flexDirection="row",
          ~borderBottomWidth=1.0,
          ~borderBottomColor=cSeparator,
          (),
        )}
      >
        {wdLabels
        ->Array.mapWithIndex((lbl, i) =>
          <Text
            key={Int.toString(i)}
            style={style(
              ~flex=1.0,
              ~textAlign="center",
              ~fontSize=11.0,
              ~color=cTextMuted,
              ~paddingVertical=4.0,
              (),
            )}
          >
            {React.string(lbl)}
          </Text>
        )
        ->React.array}
      </View>
      {Array.fromInitializer(~length=rowCount, rowIdx => {
        let row = cells->Array.slice(~start=rowIdx * 7, ~end=rowIdx * 7 + 7)
        <View
          key={Int.toString(rowIdx)}
          style={style(
            ~flexDirection="row",
            ~borderBottomWidth=1.0,
            ~borderBottomColor=cSeparator,
            (),
          )}
        >
          {row
          ->Array.map(d => {
            let k = DateOnly.toString(d)
            let isSelected = DateOnly.equals(d, selectedDate)
            let isToday = DateOnly.equals(d, appState.today)
            let isOutside = !UiShared.isSameMonthForSystem(d, selectedDate, calendarSystem)
            let dayTasks = Map.get(tasksByDate, k)->Option.getOr([])
            let shown = dayTasks->Array.slice(~start=0, ~end=3)
            let overflow = Array.length(dayTasks) - Array.length(shown)

            <TouchableOpacity
              key=k
              activeOpacity=0.7
              style={style(
                ~flex=1.0,
                ~minHeight=82.0,
                ~padding=2.0,
                ~borderRightWidth=1.0,
                ~borderRightColor=cSeparator,
                ~backgroundColor=isSelected ? cSelected : "transparent",
                ~borderWidth=isSelected ? 1.5 : 0.0,
                ~borderColor=isSelected ? cAccent : "transparent",
                ~opacity=isOutside ? 0.55 : 1.0,
                (),
              )}
              accessibilityLabel={`${UiShared.formatDayHeader(d, calendarSystem)}, ${Int.toString(Array.length(dayTasks))} tasks`}
              onPress={() => {
                if isSelected {
                  onOpenDayFromMonth(d)
                } else {
                  onSelectDate(d)
                }
              }}
            >
              <View
                style={style(
                  ~flexDirection="row",
                  ~alignItems="center",
                  ~justifyContent="space-between",
                  (),
                )}
              >
                <Text
                  style={style(
                    ~fontSize=11.0,
                    ~fontWeight=isToday ? "600" : "400",
                    ~color=isToday ? cOnAccent : cText,
                    ~backgroundColor=isToday ? cAccent : "transparent",
                    ~borderRadius=9.0,
                    ~width=18.0,
                    ~height=18.0,
                    ~textAlign="center",
                    ~lineHeight=18.0,
                    (),
                  )}
                >
                  {React.string(Int.toString(UiShared.dayNumberForSystem(d, calendarSystem)))}
                </Text>
                <TouchableOpacity
                  style=addBtnStyle
                  accessibilityLabel={`Add task on ${UiShared.formatDayHeader(d, calendarSystem)}`}
                  onPress={() => onCreateOnDate(d)}
                >
                  {Icons.plusIcon(~size=13)}
                </TouchableOpacity>
              </View>
              <View>
                {shown
                ->Array.map(t => {
                  let done = Icons.normalizeUiState(t.status) == Done
                  <View
                    key={t.id}
                    style={style(
                      ~flexDirection="row",
                      ~alignItems="center",
                      ~gap=2.0,
                      ~marginTop=2.0,
                      (),
                    )}
                  >
                    {Icons.stateGlyph(~status=t.status, ~size=10)}
                    <Text
                      style={style(
                        ~flex=1.0,
                        ~fontSize=10.0,
                        ~color=done ? cTextMuted : cText,
                        (),
                      )}
                      numberOfLines=1
                    >
                      {React.string(t.title)}
                    </Text>
                  </View>
                })
                ->React.array}
                {overflow > 0
                  ? <TouchableOpacity
                      onPress={() => onOpenDayFromMonth(d)}
                      accessibilityLabel={`Show ${Int.toString(overflow)} more tasks`}
                    >
                      <Text style={style(~fontSize=10.0, ~color=cAccent, ~marginTop=2.0, ())}>
                        {React.string(`+${Int.toString(overflow)}`)}
                      </Text>
                    </TouchableOpacity>
                  : React.null}
              </View>
            </TouchableOpacity>
          })
          ->React.array}
        </View>
      })
      ->React.array}
    </ScrollView>
  }

  let renderWeekView = () => {
    let oneLetter = UiShared.weekdayOneLetterLabels(weekStart)

    <ScrollView
      style={style(~flex=1.0, ())}
      contentContainerStyle={style(~paddingBottom=24.0, ())}
    >
      <View
        style={style(
          ~flexDirection="row",
          ~borderBottomWidth=1.0,
          ~borderBottomColor=cSeparator,
          (),
        )}
      >
        {weekDays
        ->Array.mapWithIndex((d, idx) => {
          let k = DateOnly.toString(d)
          let hasTasks = Map.get(tasksByDate, k)->Option.mapOr(false, arr => Array.length(arr) > 0)
          let isSel = DateOnly.equals(d, selectedDate)
          <TouchableOpacity
            key=k
            style={style(
              ~flex=1.0,
              ~alignItems="center",
              ~paddingVertical=6.0,
              ~backgroundColor=isSel ? cSelected : "transparent",
              (),
            )}
            onPress={() => onSelectDate(d)}
          >
            <Text style={style(~fontSize=11.0, ~color=isSel ? cAccent : cTextMuted, ())}>
              {React.string(oneLetter->Array.getUnsafe(idx))}
            </Text>
            <View
              style={style(
                ~width=5.0,
                ~height=5.0,
                ~borderRadius=2.5,
                ~marginTop=3.0,
                ~backgroundColor=hasTasks ? cAccent : "transparent",
                (),
              )}
            />
          </TouchableOpacity>
        })
        ->React.array}
      </View>

      <ScrollView
        horizontal=true
        showsHorizontalScrollIndicator=false
        contentContainerStyle={style(
          ~flexDirection="row",
          ~padding=8.0,
          ~gap=8.0,
          (),
        )}
      >
        {weekDays
        ->Array.map(d => {
          let k = DateOnly.toString(d)
          let isSel = DateOnly.equals(d, selectedDate)
          let isToday = DateOnly.equals(d, appState.today)
          let dayTasks = Map.get(tasksByDate, k)->Option.getOr([])

          <TouchableOpacity
            key=k
            activeOpacity=0.9
            style={style(
              ~width=160.0,
              ~minHeight=320.0,
              ~padding=8.0,
              ~borderWidth=isSel ? 2.0 : 1.0,
              ~borderColor=isSel ? cAccent : cSeparator,
              ~borderRadius=6.0,
              ~backgroundColor=cSurface,
              (),
            )}
            accessibilityLabel={UiShared.formatDayHeader(d, calendarSystem)}
            onPress={() => onSelectDate(d)}
          >
            <View
              style={style(
                ~flexDirection="row",
                ~alignItems="center",
                ~justifyContent="space-between",
                (),
              )}
            >
              <View
                style={style(~flex=1.0, ~flexDirection="row", ~alignItems="center", ~gap=4.0, ())}
              >
                <Text style={style(~fontSize=12.0, ~color=cTextMuted, ())}>
                  {React.string(UiShared.weekdayShortName(d))}
                </Text>
                <Text
                  style={style(
                    ~fontSize=13.0,
                    ~fontWeight="600",
                    ~color=isToday ? cOnAccent : cText,
                    ~backgroundColor=isToday ? cAccent : "transparent",
                    ~borderRadius=9.0,
                    ~width=18.0,
                    ~height=18.0,
                    ~textAlign="center",
                    ~lineHeight=18.0,
                    (),
                  )}
                >
                  {React.string(Int.toString(UiShared.dayNumberForSystem(d, calendarSystem)))}
                </Text>
              </View>
              <TouchableOpacity
                style=addBtnStyle
                accessibilityLabel={`Add task on ${UiShared.formatDayHeader(d, calendarSystem)}`}
                onPress={() => onCreateOnDate(d)}
              >
                {Icons.plusIcon(~size=14)}
              </TouchableOpacity>
            </View>

            <View style={style(~marginTop=8.0, ())}>
              {dayTasks
              ->Array.map(t => {
                let blocking = UiShared.blockingPrereqs(t.id, appState)
                let blockedCount = Array.length(blocking)
                let overdue = UiShared.isTaskOverdue(t, ~today=appState.today)
                let done = Icons.normalizeUiState(t.status) == Done
                let projName =
                  t.projectId->Option.flatMap(pid => Map.get(projectById, pid))->Option.map(p => p.name)

                <View
                  key={t.id}
                  style={style(
                    ~flexDirection="row",
                    ~alignItems="flex-start",
                    ~gap=4.0,
                    ~padding=6.0,
                    ~marginBottom=6.0,
                    ~borderWidth=1.0,
                    ~borderColor=blockedCount > 0 ? cBlocked : cSeparator,
                    ~borderStyle=blockedCount > 0 ? "dashed" : "solid",
                    ~borderLeftWidth=overdue ? 3.0 : 1.0,
                    ~borderLeftColor=overdue ? cDanger : blockedCount > 0 ? cBlocked : cSeparator,
                    ~borderRadius=4.0,
                    ~backgroundColor=cSurface,
                    (),
                  )}
                >
                  <TouchableOpacity
                    style={style(~padding=2.0, ())}
                    accessibilityLabel={`Advance state of ${t.title}`}
                    onPress={() => onAdvanceState(t)}
                  >
                    {Icons.stateGlyph(~status=t.status, ~size=16)}
                  </TouchableOpacity>
                  <TouchableOpacity
                    style={style(~flex=1.0, ())}
                    onPress={() => onOpenTask(t)}
                  >
                    <Text
                      style={style(
                        ~fontSize=13.0,
                        ~color=done ? cTextMuted : cText,
                        (),
                      )}
                      numberOfLines=2
                    >
                      {React.string(t.title)}
                    </Text>
                    {Option.isSome(projName) || blockedCount > 0 || overdue
                      ? <View style=metaRowStyle>
                          {switch projName {
                          | Some(name) =>
                            <Text style=metaTextStyle numberOfLines=1>
                              {React.string(name)}
                            </Text>
                          | None => React.null
                          }}
                          {blockedCount > 0
                            ? <View style={style(~flexDirection="row", ~alignItems="center", ~gap=2.0, ())}>
                                {Icons.blockedGlyph(~size=12)}
                                <Text style=metaTextStyle>
                                  {React.string(Int.toString(blockedCount))}
                                </Text>
                              </View>
                            : React.null}
                          {overdue
                            ? <Text style={style(~fontSize=12.0, ~color=cDanger, ())}>
                                {React.string("Overdue")}
                              </Text>
                            : React.null}
                        </View>
                      : React.null}
                  </TouchableOpacity>
                  <TouchableOpacity
                    style={style(~width=28.0, ~height=28.0, ~alignItems="center", ~justifyContent="center", ())}
                    accessibilityLabel={`Actions for ${t.title}`}
                    onPress={() => onOpenRowMenu(t)}
                  >
                    {Icons.moreIcon()}
                  </TouchableOpacity>
                </View>
              })
              ->React.array}
            </View>
          </TouchableOpacity>
        })
        ->React.array}
      </ScrollView>
    </ScrollView>
  }

  let renderDayView = () => {
    let k = DateOnly.toString(selectedDate)
    let dayTasks = Map.get(tasksByDate, k)->Option.getOr([])

    <ScrollView
      style={style(~flex=1.0, ())}
      contentContainerStyle={style(~padding=16.0, ~paddingBottom=32.0, ())}
    >
      {Array.length(dayTasks) == 0
        ? <View style=emptyBoxStyle>
            <Text style={style(~fontSize=15.0, ~color=cTextMuted, ~marginBottom=16.0, ())}>
              {React.string("Nothing scheduled")}
            </Text>
            <TouchableOpacity style=primaryBtnStyle onPress={() => onCreateOnDate(selectedDate)}>
              <Text style=primaryBtnTextStyle> {React.string("Add task")} </Text>
            </TouchableOpacity>
          </View>
        : <View>
            {dayTasks
            ->Array.map(t => {
              let blocking = UiShared.blockingPrereqs(t.id, appState)
              let blockedCount = Array.length(blocking)
              let overdue = UiShared.isTaskOverdue(t, ~today=appState.today)
              let done = Icons.normalizeUiState(t.status) == Done
              let projName =
                t.projectId->Option.flatMap(pid => Map.get(projectById, pid))->Option.map(p => p.name)
              let waitNames = blocking->Array.map(p => p.title)->Array.join(", ")

              <View
                key={t.id}
                style={style(
                  ~flexDirection="row",
                  ~alignItems="flex-start",
                  ~gap=8.0,
                  ~paddingVertical=10.0,
                  ~paddingHorizontal=4.0,
                  ~borderBottomWidth=1.0,
                  ~borderBottomColor=cSeparator,
                  ~borderLeftWidth=overdue ? 3.0 : 0.0,
                  ~borderLeftColor=overdue ? cDanger : "transparent",
                  (),
                )}
              >
                <TouchableOpacity
                  style={style(~width=36.0, ~height=36.0, ~alignItems="center", ~justifyContent="center", ())}
                  accessibilityLabel={`Advance state of ${t.title}`}
                  onPress={() => onAdvanceState(t)}
                >
                  {Icons.stateGlyph(~status=t.status, ~size=20)}
                </TouchableOpacity>
                <TouchableOpacity
                  style={style(~flex=1.0, ~paddingVertical=4.0, ())}
                  onPress={() => onOpenTask(t)}
                >
                  <Text
                    style={style(~fontSize=16.0, ~color=done ? cTextMuted : cText, ())}
                    numberOfLines=3
                  >
                    {React.string(t.title)}
                  </Text>
                  {Option.isSome(projName) || blockedCount > 0 || overdue
                    ? <View style=metaRowStyle>
                        {switch projName {
                        | Some(name) =>
                          <Text style=metaTextStyle numberOfLines=1>
                            {React.string(name)}
                          </Text>
                        | None => React.null
                        }}
                        {blockedCount > 0
                          ? <View
                              style={style(
                                ~flexDirection="row",
                                ~flexWrap="wrap",
                                ~alignItems="center",
                                ~gap=2.0,
                                (),
                              )}
                            >
                              {Icons.blockedGlyph(~size=13)}
                              <Text style=metaTextStyle>
                                {React.string(`waiting on ${waitNames}`)}
                              </Text>
                            </View>
                          : React.null}
                        {overdue
                          ? <Text style={style(~fontSize=12.0, ~color=cDanger, ())}>
                              {React.string("Overdue")}
                            </Text>
                          : React.null}
                      </View>
                    : React.null}
                </TouchableOpacity>
                <TouchableOpacity
                  style={style(~width=36.0, ~height=36.0, ~alignItems="center", ~justifyContent="center", ())}
                  accessibilityLabel={`Actions for ${t.title}`}
                  onPress={() => onOpenRowMenu(t)}
                >
                  {Icons.moreIcon()}
                </TouchableOpacity>
              </View>
            })
            ->React.array}
            <View
              style={style(
                ~flexDirection="row",
                ~marginTop=16.0,
                (),
              )}
            >
              <TouchableOpacity
                style=outlineBtnStyle
                onPress={() => onCreateOnDate(selectedDate)}
              >
                {Icons.plusIcon(~size=18)}
                <Text style=outlineBtnTextStyle> {React.string("Add task")} </Text>
              </TouchableOpacity>
            </View>
          </View>}
    </ScrollView>
  }

  <View style={style(~flex=1.0, ~backgroundColor=cBg, ())}>
    <View
      style={style(
        ~flexDirection="row",
        ~alignItems="center",
        ~paddingHorizontal=8.0,
        ~paddingVertical=4.0,
        ~borderBottomWidth=1.0,
        ~borderBottomColor=cSeparator,
        (),
      )}
    >
      <TouchableOpacity
        style=iconBtnStyle
        accessibilityLabel="Previous period"
        onPress={() => stepPeriod(-1)}
      >
        {Icons.chevronLeftIcon()}
      </TouchableOpacity>
      <TouchableOpacity
        style=periodTitleStyle
        accessibilityLabel="Jump to date"
        onPress={() => {
          setJumpStr(_ => DateOnly.toString(selectedDate))
          setShowJumpPicker(_ => true)
        }}
      >
        <Text
          style={style(~fontSize=16.0, ~fontWeight="600", ~color=cText, ())}
          numberOfLines=1
        >
          {React.string(periodTitle)}
        </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style=iconBtnStyle
        accessibilityLabel="Next period"
        onPress={() => stepPeriod(1)}
      >
        {Icons.chevronRightIcon()}
      </TouchableOpacity>
    </View>

    {switch mode {
    | MonthMode => renderMonthView()
    | WeekMode => renderWeekView()
    | DayMode => renderDayView()
    }}

    {showJumpPicker
      ? <UiShared.BottomSheet title="Jump to date" onClose={() => setShowJumpPicker(_ => false)}>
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
              (),
            )}
            placeholder="YYYY-MM-DD"
            placeholderTextColor=cTextMuted
            value={jumpStr}
            onChangeText={v => setJumpStr(_ => v)}
          />
          <View
            style={style(
              ~flexDirection="row",
              ~gap=8.0,
              ~marginTop=12.0,
              (),
            )}
          >
            <TouchableOpacity
              style={style(
                ~flex=1.0,
                ~alignItems="center",
                ~borderWidth=1.0,
                ~borderColor=cBorder,
                ~borderRadius=4.0,
                ~paddingVertical=10.0,
                (),
              )}
              onPress={() => {
                onSelectDate(appState.today)
                setShowJumpPicker(_ => false)
              }}
            >
              <Text style=outlineBtnTextStyle> {React.string("Today")} </Text>
            </TouchableOpacity>
            <TouchableOpacity
              style={style(
                ~flex=1.0,
                ~alignItems="center",
                ~backgroundColor=cAccent,
                ~borderRadius=4.0,
                ~paddingVertical=10.0,
                (),
              )}
              onPress={() => {
                switch DateOnly.fromString(jumpStr) {
                | Ok(d) =>
                  onSelectDate(d)
                  setShowJumpPicker(_ => false)
                | Error(_) => ()
                }
              }}
            >
              <Text style=primaryBtnTextStyle> {React.string("Jump")} </Text>
            </TouchableOpacity>
          </View>
        </UiShared.BottomSheet>
      : React.null}
  </View>
}
