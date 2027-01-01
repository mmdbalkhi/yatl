// Task List view — state filter, search, overdue-then-date-then-undated ordering,
// collapsed Done section, 1s completion dwell to prevent mis-taps, and spec empty states.

open Types
open RN

type listStateFilter =
  | FilterAll
  | FilterTodo
  | FilterDoing
  | FilterDone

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

let primaryBtnStyle = style(
  ~backgroundColor=cAccent,
  ~borderRadius=4.0,
  ~paddingHorizontal=16.0,
  ~paddingVertical=10.0,
  (),
)

let outlineBtnStyle = style(
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~paddingHorizontal=16.0,
  ~paddingVertical=10.0,
  (),
)

@react.component
let make = (
  ~appState: AppState.t,
  ~projectById: Map.t<string, project>,
  ~calendarSystem: calendarSystem,
  ~stateFilter: listStateFilter,
  ~onChangeStateFilter: listStateFilter => unit,
  ~searchQuery: string,
  ~onClearFilters: unit => unit,
  ~recentlyCompletedIds: Set.t<string>,
  ~selectedRowTaskId: option<string>,
  ~onAdvanceState: task => unit,
  ~onOpenTask: task => unit,
  ~onOpenRowMenu: task => unit,
  ~onOpenCreate: unit => unit,
) => {
  let (doneExpanded, setDoneExpanded) = React.useState(() => false)

  let q = UiShared.normalizeSearch(searchQuery)

  let searchMatched =
    appState.tasks->Array.filter(t => {
      if String.length(q) == 0 {
        true
      } else {
        let projName =
          t.projectId
          ->Option.flatMap(pid => Map.get(projectById, pid))
          ->Option.mapOr("", p => p.name)
        String.includes(UiShared.normalizeSearch(t.title), q) ||
        String.includes(UiShared.normalizeSearch(projName), q)
      }
    })

  // Order per UI-SPEC.md: overdue, then by date, then undated; DOING first within a day.
  let sortSpecOrder = (arr: array<task>): array<task> => {
    let copy = Array.copy(arr)
    copy->Array.sort((a, b) => {
      let aOver = UiShared.isTaskOverdue(a, ~today=appState.today)
      let bOver = UiShared.isTaskOverdue(b, ~today=appState.today)
      if aOver != bOver {
        aOver ? Ordering.less : Ordering.greater
      } else {
        let dateCmp = switch (a.scheduledDate, b.scheduledDate) {
        | (Some(da), Some(db)) => Int.compare(DateOnly.toEpochDay(da), DateOnly.toEpochDay(db))
        | (Some(_), None) => Ordering.less
        | (None, Some(_)) => Ordering.greater
        | (None, None) => Ordering.equal
        }
        if dateCmp != Ordering.equal {
          dateCmp
        } else {
          let aDoing = Icons.normalizeUiState(a.status) == InProgress ? 0 : 1
          let bDoing = Icons.normalizeUiState(b.status) == InProgress ? 0 : 1
          let sCmp = Int.compare(aDoing, bDoing)
          sCmp != Ordering.equal ? sCmp : Int.compare(a.sortOrder, b.sortOrder)
        }
      }
    })
    copy
  }

  let (activeRows, doneRows) = switch stateFilter {
  | FilterAll =>
    let active = searchMatched->Array.filter(t =>
      Icons.normalizeUiState(t.status) != Done || Set.has(recentlyCompletedIds, t.id)
    )
    let done = searchMatched->Array.filter(t =>
      Icons.normalizeUiState(t.status) == Done && !Set.has(recentlyCompletedIds, t.id)
    )
    (sortSpecOrder(active), sortSpecOrder(done))
  | FilterTodo =>
    (
      sortSpecOrder(searchMatched->Array.filter(t => Icons.normalizeUiState(t.status) == Todo)),
      [],
    )
  | FilterDoing =>
    (
      sortSpecOrder(
        searchMatched->Array.filter(t => Icons.normalizeUiState(t.status) == InProgress),
      ),
      [],
    )
  | FilterDone =>
    (
      sortSpecOrder(searchMatched->Array.filter(t => Icons.normalizeUiState(t.status) == Done)),
      [],
    )
  }

  let allTasksCount = Array.length(appState.tasks)
  let allDone =
    allTasksCount > 0 &&
    appState.tasks->Array.every(t => Icons.normalizeUiState(t.status) == Done)

  let renderRow = (t: task) => {
    let blocking = UiShared.blockingPrereqs(t.id, appState)
    let blockedCount = Array.length(blocking)
    let overdue = UiShared.isTaskOverdue(t, ~today=appState.today)
    let done = Icons.normalizeUiState(t.status) == Done
    let isSel = selectedRowTaskId == Some(t.id)
    let projName =
      t.projectId->Option.flatMap(pid => Map.get(projectById, pid))->Option.map(p => p.name)
    let dateText =
      t.scheduledDate->Option.map(d =>
        UiShared.formatShortDate(d, ~today=appState.today, ~system=calendarSystem)
      )

    let srParts = [
      t.title,
      Icons.uiStateLabel(t.status),
      dateText->Option.getOr("No date"),
      blockedCount > 0 ? `waiting on ${Int.toString(blockedCount)}` : "",
    ]->Array.filter(s => String.length(s) > 0)

    <View
      key={t.id}
      style={style(
        ~flexDirection="row",
        ~alignItems="center",
        ~paddingVertical=6.0,
        ~paddingHorizontal=4.0,
        ~borderBottomWidth=1.0,
        ~borderBottomColor=cSeparator,
        ~backgroundColor=isSel ? cSelected : "transparent",
        (),
      )}
    >
      <TouchableOpacity
        style={style(~width=44.0, ~height=44.0, ~alignItems="center", ~justifyContent="center", ())}
        accessibilityLabel={`Advance state of ${t.title}`}
        onPress={() => onAdvanceState(t)}
      >
        {Icons.stateGlyph(~status=t.status, ~size=20)}
      </TouchableOpacity>
      <TouchableOpacity
        style={style(~flex=1.0, ~paddingHorizontal=8.0, ~paddingVertical=4.0, ())}
        accessibilityLabel={Array.join(srParts, ", ")}
        onPress={() => onOpenTask(t)}
        onLongPress={() => onOpenRowMenu(t)}
      >
        <Text
          style={style(
            ~fontSize=16.0,
            ~color=done ? cTextMuted : cText,
            (),
          )}
          numberOfLines=2
        >
          {React.string(t.title)}
        </Text>
        {Option.isSome(dateText) || Option.isSome(projName) || blockedCount > 0
          ? <View
              style={style(
                ~flexDirection="row",
                ~flexWrap="wrap",
                ~alignItems="center",
                ~gap=4.0,
                ~marginTop=2.0,
                (),
              )}
            >
              {switch dateText {
              | Some(dt) =>
                <Text
                  style={style(
                    ~fontSize=13.0,
                    ~color=overdue ? cDanger : cTextMuted,
                    (),
                  )}
                >
                  {React.string(overdue ? `${dt} · Overdue` : dt)}
                </Text>
              | None => React.null
              }}
              {Option.isSome(dateText) && Option.isSome(projName)
                ? <Text style={style(~fontSize=13.0, ~color=cTextMuted, ())}>
                    {React.string("·")}
                  </Text>
                : React.null}
              {switch projName {
              | Some(name) =>
                <Text
                  style={style(~fontSize=13.0, ~color=cTextMuted, ())}
                  numberOfLines=1
                >
                  {React.string(name)}
                </Text>
              | None => React.null
              }}
              {(Option.isSome(dateText) || Option.isSome(projName)) && blockedCount > 0
                ? <Text style={style(~fontSize=13.0, ~color=cTextMuted, ())}>
                    {React.string("·")}
                  </Text>
                : React.null}
              {blockedCount > 0
                ? <View
                    style={style(
                      ~flexDirection="row",
                      ~alignItems="center",
                      ~gap=2.0,
                      (),
                    )}
                  >
                    {Icons.blockedGlyph(~size=13)}
                    <Text style={style(~fontSize=13.0, ~color=cBlocked, ())}>
                      {React.string(Int.toString(blockedCount))}
                    </Text>
                  </View>
                : React.null}
            </View>
          : React.null}
      </TouchableOpacity>
      <TouchableOpacity
        style={style(~width=40.0, ~height=40.0, ~alignItems="center", ~justifyContent="center", ())}
        accessibilityLabel={`Row actions for ${t.title}`}
        onPress={() => onOpenRowMenu(t)}
      >
        {Icons.moreIcon()}
      </TouchableOpacity>
    </View>
  }

  let renderDoneCollapse = () =>
    <View>
      <TouchableOpacity
        style={style(~paddingVertical=12.0, ~alignItems="center", ())}
        onPress={() => setDoneExpanded(v => !v)}
      >
        <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())}>
          {React.string(
            `${doneExpanded ? "▾" : "▸"} Done (${Int.toString(Array.length(doneRows))})`,
          )}
        </Text>
      </TouchableOpacity>
      {doneExpanded ? doneRows->Array.map(renderRow)->React.array : React.null}
    </View>

  <View style={style(~flex=1.0, ~backgroundColor=cBg, ())}>
    <View
      style={style(
        ~paddingHorizontal=16.0,
        ~paddingVertical=8.0,
        ~borderBottomWidth=1.0,
        ~borderBottomColor=cSeparator,
        (),
      )}
    >
      <View
        style={style(
          ~flexDirection="row",
          ~borderWidth=1.0,
          ~borderColor=cSeparator,
          ~borderRadius=4.0,
          ~overflow="hidden",
          (),
        )}
      >
        <TouchableOpacity
          style={segBtnStyle(stateFilter == FilterAll)}
          onPress={() => onChangeStateFilter(FilterAll)}
        >
          <Text style={segTextStyle(stateFilter == FilterAll)}> {React.string("All")} </Text>
        </TouchableOpacity>
        <TouchableOpacity
          style={segBtnStyle(stateFilter == FilterTodo)}
          onPress={() => onChangeStateFilter(FilterTodo)}
        >
          <Text style={segTextStyle(stateFilter == FilterTodo)}> {React.string("TODO")} </Text>
        </TouchableOpacity>
        <TouchableOpacity
          style={segBtnStyle(stateFilter == FilterDoing)}
          onPress={() => onChangeStateFilter(FilterDoing)}
        >
          <Text style={segTextStyle(stateFilter == FilterDoing)}> {React.string("DOING")} </Text>
        </TouchableOpacity>
        <TouchableOpacity
          style={segBtnStyle(stateFilter == FilterDone)}
          onPress={() => onChangeStateFilter(FilterDone)}
        >
          <Text style={segTextStyle(stateFilter == FilterDone)}> {React.string("DONE")} </Text>
        </TouchableOpacity>
      </View>
    </View>

    <ScrollView
      style={style(~flex=1.0, ())}
      contentContainerStyle={style(~padding=16.0, ~paddingBottom=32.0, ())}
    >
      {if allTasksCount == 0 {
        <View style={style(~alignItems="center", ~paddingVertical=32.0, ())}>
          <Text style={style(~fontSize=15.0, ~color=cTextMuted, ~marginBottom=16.0, ())}>
            {React.string("No tasks yet")}
          </Text>
          <TouchableOpacity style=primaryBtnStyle onPress={() => onOpenCreate()}>
            <Text style={style(~fontSize=14.0, ~fontWeight="600", ~color=cOnAccent, ())}>
              {React.string("Add task")}
            </Text>
          </TouchableOpacity>
        </View>
      } else if (
        stateFilter == FilterAll &&
        String.length(q) == 0 &&
        allDone &&
        Array.length(activeRows) == 0
      ) {
        <View>
          <View style={style(~alignItems="center", ~paddingVertical=32.0, ())}>
            <Text style={style(~fontSize=20.0, ~color=cText, ~marginBottom=8.0, ())}>
              {React.string("∄ t ∈ T : ¬done(t)")}
            </Text>
            <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
              {React.string("Everything is done")}
            </Text>
          </View>
          {Array.length(doneRows) > 0 ? renderDoneCollapse() : React.null}
        </View>
      } else if Array.length(activeRows) == 0 && Array.length(doneRows) == 0 {
        <View style={style(~alignItems="center", ~paddingVertical=32.0, ())}>
          <Text style={style(~fontSize=15.0, ~color=cTextMuted, ~marginBottom=16.0, ())}>
            {React.string("No tasks match")}
          </Text>
          <TouchableOpacity style=outlineBtnStyle onPress={() => onClearFilters()}>
            <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())}>
              {React.string("Clear filter")}
            </Text>
          </TouchableOpacity>
        </View>
      } else {
        <View>
          {activeRows->Array.map(renderRow)->React.array}
          {Array.length(doneRows) > 0 ? renderDoneCollapse() : React.null}
        </View>
      }}
    </ScrollView>
  </View>
}
