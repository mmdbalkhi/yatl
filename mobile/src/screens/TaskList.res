// Task List screen — ReScript port of blueprint TaskListView.
// Holds UI state (filter, search) in ReScript; receives appState + callbacks from App.tsx.

open Types
open RN

type listFilter =
  | All
  | Todo
  | Doing
  | Done

let listFilterLabel = (f: listFilter): string =>
  switch f {
  | All => "All"
  | Todo => "TODO"
  | Doing => "DOING"
  | Done => "DONE"
  }

@react.component
let make = (
  ~appState: AppState.t,
  ~projectById: Map.t<string, project>,
  ~calendarSystem: calendarSystem,
  ~onAdvanceState: task => unit,
  ~onOpenTask: task => unit,
  ~onOpenRowMenu: task => unit,
  ~onOpenCreate: unit => unit,
) => {
  let (filter, setFilter) = React.useState(() => All)
  let (searchQuery, setSearchQuery) = React.useState(() => "")
  let (_recentlyCompletedIds, _setRecentlyCompletedIds) = React.useState(() => Set.make())
  let (selectedRowTaskId, setSelectedRowTaskId) = React.useState(() => (None: option<string>))

  let filterToRes = (f: listFilter): MobileTaskListView.listStateFilter =>
    switch f {
    | All => MobileTaskListView.FilterAll
    | Todo => MobileTaskListView.FilterTodo
    | Doing => MobileTaskListView.FilterDoing
    | Done => MobileTaskListView.FilterDone
    }

  let resToFilter = (f: MobileTaskListView.listStateFilter): listFilter =>
    switch f {
    | MobileTaskListView.FilterAll => All
    | MobileTaskListView.FilterTodo => Todo
    | MobileTaskListView.FilterDoing => Doing
    | MobileTaskListView.FilterDone => Done
    }

  let onChangeFilter = (f: listFilter) => {
    setFilter(_ => f)
    setSelectedRowTaskId(_ => None)
  }

  let onSearchChange = (v: string) => {
    setSearchQuery(_ => v)
    setSelectedRowTaskId(_ => None)
  }

  let onClearFilters = () => {
    setSearchQuery(_ => "")
    setFilter(_ => All)
    setSelectedRowTaskId(_ => None)
  }

  <View style={style(~flex=1.0, ~backgroundColor=cBg, ())}>
    <View
      style={style(
        ~flexDirection="row",
        ~alignItems="center",
        ~gap=8.0,
        ~paddingHorizontal=16.0,
        ~paddingVertical=8.0,
        ~borderBottomWidth=1.0,
        ~borderBottomColor=cSeparator,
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
        placeholder="Search tasks…"
        placeholderTextColor=cTextMuted
        value=searchQuery
        onChangeText=onSearchChange
      />
      {String.length(searchQuery) > 0
        ? <TouchableOpacity
            style={style(
              ~width=40.0,
              ~height=40.0,
              ~alignItems="center",
              ~justifyContent="center",
              (),
            )}
            accessibilityLabel="Clear search"
            onPress={() => onClearFilters()}
          >
            {Icons.closeIcon(~size=18)}
          </TouchableOpacity>
        : React.null}
    </View>

    <MobileTaskListView
      appState
      projectById
      calendarSystem
      stateFilter={filterToRes(filter)}
      onChangeStateFilter={f => onChangeFilter(resToFilter(f))}
      searchQuery
      onClearFilters
      recentlyCompletedIds=_recentlyCompletedIds
      selectedRowTaskId
      onAdvanceState
      onOpenTask
      onOpenRowMenu
      onOpenCreate
    />
  </View>
}
