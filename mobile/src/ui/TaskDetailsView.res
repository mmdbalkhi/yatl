// Task details — full screen (pushed, no bottom bar).
// Editable title, TODO/DOING/DONE segmented control, Date & Project rows,
// Waits for (prerequisites), Blocks (dependents), and Notes.

open Types
open RN

let inputStyle = style(
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~paddingHorizontal=10.0,
  ~paddingVertical=10.0,
  ~fontSize=16.0,
  ~color=cText,
  ~backgroundColor=cSurface,
  (),
)

let notesInputStyle = style(
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~paddingHorizontal=10.0,
  ~paddingVertical=10.0,
  ~fontSize=15.0,
  ~color=cText,
  ~backgroundColor=cSurface,
  ~minHeight=100.0,
  ~textAlignVertical="top",
  (),
)

let sectionTitleStyle = style(
  ~fontSize=14.0,
  ~fontWeight="600",
  ~color=cTextMuted,
  ~marginTop=16.0,
  ~marginBottom=8.0,
  (),
)

let detailRowStyle = style(
  ~flexDirection="row",
  ~alignItems="center",
  ~justifyContent="space-between",
  ~paddingVertical=12.0,
  ~borderBottomWidth=1.0,
  ~borderBottomColor=cSeparator,
  (),
)

let detailLabelStyle = style(~fontSize=14.0, ~color=cTextMuted, ())
let detailValueStyle = style(
  ~flexDirection="row",
  ~alignItems="center",
  ~gap=4.0,
  ~flexShrink=1.0,
  (),
)

let outlineBtnStyle = style(
  ~flexDirection="row",
  ~alignItems="center",
  ~alignSelf="flex-start",
  ~gap=4.0,
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~paddingHorizontal=12.0,
  ~paddingVertical=8.0,
  ~marginTop=4.0,
  (),
)

let outlineBtnTextStyle = style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())

let iconBtnStyle = style(
  ~width=40.0,
  ~height=40.0,
  ~alignItems="center",
  ~justifyContent="center",
  (),
)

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
  let (titleDraft, setTitleDraft) = React.useState(() => task.title)
  let (descDraft, setDescDraft) = React.useState(() => task.description)
  let (showDateSheet, setShowDateSheet) = React.useState(() => false)
  let (showProjectSheet, setShowProjectSheet) = React.useState(() => false)
  let (pickerMode, setPickerMode) = React.useState(() => (None: option<[#prerequisite | #dependent]>))

  React.useEffect1(() => {
    setTitleDraft(_ => task.title)
    setDescDraft(_ => task.description)
    None
  }, [task.id])

  let taskById = Map.make()
  appState.tasks->Array.forEach(t => Map.set(taskById, t.id, t))

  let prereqDeps = appState.dependencies->Array.filter(d => d.successorId == task.id)
  let dependentDeps = appState.dependencies->Array.filter(d => d.predecessorId == task.id)

  let uiState = Icons.normalizeUiState(task.status)
  let overdue = UiShared.isTaskOverdue(task, ~today=appState.today)
  let dateLabel =
    switch task.scheduledDate {
    | Some(d) =>
      let base = UiShared.formatDetailDate(d, ~system=calendarSystem)
      overdue ? `${base} · Overdue` : base
    | None => "No date"
    }
  let projectLabel =
    task.projectId
    ->Option.flatMap(pid => Map.get(projectById, pid))
    ->Option.mapOr("None", p => p.name)

  let commitTitle = () => {
    let trimmed = String.trim(titleDraft)
    if String.length(trimmed) > 0 && trimmed != task.title {
      onUpdateTitle(trimmed)
    } else if String.length(trimmed) == 0 {
      setTitleDraft(_ => task.title)
    }
  }

  let commitDesc = () => {
    if descDraft != task.description {
      onUpdateDescription(descDraft)
    }
  }

  let renderSegBtn = (label, target) => {
    let active = uiState == target
    <TouchableOpacity
      key=label
      style={style(
        ~flex=1.0,
        ~alignItems="center",
        ~justifyContent="center",
        ~paddingVertical=8.0,
        ~borderRadius=4.0,
        ~backgroundColor=active ? cSelected : "transparent",
        (),
      )}
      onPress={() => onChangeState(target)}
    >
      <Text
        style={style(
          ~fontSize=13.0,
          ~fontWeight=active ? "600" : "500",
          ~color=active ? cAccent : cTextMuted,
          (),
        )}
      >
        {React.string(label)}
      </Text>
    </TouchableOpacity>
  }

  let renderDepRow = (d: dependency, other: task, onRemoveLabel: string) =>
    <View
      key={d.id}
      style={style(
        ~flexDirection="row",
        ~alignItems="center",
        ~gap=8.0,
        ~paddingVertical=6.0,
        (),
      )}
    >
      {Icons.stateGlyph(~status=other.status, ~size=18)}
      <TouchableOpacity
        style={style(~flex=1.0, ~paddingVertical=4.0, ())}
        onPress={() => onOpenTask(other)}
      >
        <Text
          style={style(~fontSize=15.0, ~color=cText, ())}
          numberOfLines=1
        >
          {React.string(other.title)}
        </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style=iconBtnStyle
        accessibilityLabel={`${onRemoveLabel} ${other.title}`}
        onPress={() => onRemoveDependency(d.id)}
      >
        {Icons.closeIcon(~size=18)}
      </TouchableOpacity>
    </View>

  <View
    style={style(
      ~backgroundColor=cBg,
      ~padding=16.0,
      (),
    )}
  >
    <View
      style={style(
        ~borderWidth=1.0,
        ~borderColor=cSeparator,
        ~borderRadius=6.0,
        ~padding=10.0,
        ~marginBottom=12.0,
        ~backgroundColor=cSurface,
        (),
      )}
    >
      <TextInput
        style=inputStyle
        value=titleDraft
        placeholder="Task title"
        placeholderTextColor=cTextMuted
        onChangeText={v => setTitleDraft(_ => v)}
        onBlur={_ => commitTitle()}
      />
      <View
        style={style(
          ~flexDirection="row",
          ~gap=4.0,
          ~marginTop=10.0,
          (),
        )}
      >
        {renderSegBtn("TODO", Todo)}
        {renderSegBtn("DOING", InProgress)}
        {renderSegBtn("DONE", Done)}
      </View>
    </View>

    <TouchableOpacity
      style=detailRowStyle
      accessibilityLabel="Change date"
      onPress={() => setShowDateSheet(_ => true)}
    >
      <Text style=detailLabelStyle> {React.string("Date")} </Text>
      <View style=detailValueStyle>
        <Text
          style={style(
            ~fontSize=14.0,
            ~color=overdue ? cDanger : cText,
            (),
          )}
        >
          {React.string(dateLabel)}
        </Text>
        {Icons.chevronRightIcon()}
      </View>
    </TouchableOpacity>

    <TouchableOpacity
      style=detailRowStyle
      accessibilityLabel="Change project"
      onPress={() => setShowProjectSheet(_ => true)}
    >
      <Text style=detailLabelStyle> {React.string("Project")} </Text>
      <View style=detailValueStyle>
        <Text style={style(~fontSize=14.0, ~color=cText, ())} numberOfLines=1>
          {React.string(projectLabel)}
        </Text>
        {Icons.chevronRightIcon()}
      </View>
    </TouchableOpacity>

    <TouchableOpacity
      style=detailRowStyle
      accessibilityLabel="Start Pomodoro"
      onPress={() => onStartPomodoro(task)}
    >
      <Text style=detailLabelStyle> {React.string("Pomodoro")} </Text>
      <View style=detailValueStyle>
        <Text style={style(~fontSize=14.0, ~color=cAccent, ())}>
          {React.string("Start Pomodoro")}
        </Text>
        {Icons.chevronRightIcon()}
      </View>
    </TouchableOpacity>

    <View
      style={style(
        ~marginTop=12.0,
        (),
      )}
    >
      <Text style=sectionTitleStyle> {React.string("Waits for")} </Text>
      {prereqDeps
      ->Array.filterMap(d => Map.get(taskById, d.predecessorId)->Option.map(pt => (d, pt)))
      ->Array.map(((d, pt)) =>
        renderDepRow(d, pt, "Remove prerequisite")
      )
      ->React.array}
      <TouchableOpacity
        style=outlineBtnStyle
        onPress={() => setPickerMode(_ => Some(#prerequisite))}
      >
        {Icons.plusIcon(~size=16)}
        <Text style=outlineBtnTextStyle> {React.string("Add prerequisite")} </Text>
      </TouchableOpacity>

      <Text style={style(~fontSize=14.0, ~fontWeight="600", ~color=cTextMuted, ~marginTop=16.0, ~marginBottom=8.0, ())}>
        {React.string("Blocks")}
      </Text>
      {dependentDeps
      ->Array.filterMap(d => Map.get(taskById, d.successorId)->Option.map(dt => (d, dt)))
      ->Array.map(((d, dt)) =>
        renderDepRow(d, dt, "Remove dependent")
      )
      ->React.array}
      <TouchableOpacity
        style=outlineBtnStyle
        onPress={() => setPickerMode(_ => Some(#dependent))}
      >
        {Icons.plusIcon(~size=16)}
        <Text style=outlineBtnTextStyle> {React.string("Add dependent")} </Text>
      </TouchableOpacity>
    </View>

    <View style={style(~marginTop=16.0, ())}>
      <Text style=sectionTitleStyle> {React.string("Notes")} </Text>
      <TextInput
        style=notesInputStyle
        multiline=true
        placeholder="Notes"
        placeholderTextColor=cTextMuted
        value=descDraft
        onChangeText={v => setDescDraft(_ => v)}
        onBlur={_ => commitDesc()}
      />
    </View>

    {showDateSheet
      ? <UiShared.RescheduleSheet
          today={appState.today}
          currentDate={task.scheduledDate}
          onPickDate={onReschedule}
          onClose={() => setShowDateSheet(_ => false)}
        />
      : React.null}

    {showProjectSheet
      ? <UiShared.BottomSheet title="Project" onClose={() => setShowProjectSheet(_ => false)}>
          <TouchableOpacity
            style={style(
              ~flexDirection="row",
              ~alignItems="center",
              ~justifyContent="space-between",
              ~paddingVertical=12.0,
              ~paddingHorizontal=8.0,
              ~borderBottomWidth=1.0,
              ~borderBottomColor=cSeparator,
              (),
            )}
            onPress={() => {
              onChangeProject(None)
              setShowProjectSheet(_ => false)
            }}
          >
            <Text style={style(~fontSize=15.0, ~color=cText, ())}>
              {React.string("No project")}
            </Text>
            {Option.isNone(task.projectId) ? Icons.checkIcon(~size=18) : React.null}
          </TouchableOpacity>
          {UiShared.sortedProjects(appState)
          ->Array.filter(p => !p.archived)
          ->Array.map(p =>
            <TouchableOpacity
              key={p.id}
              style={style(
                ~flexDirection="row",
                ~alignItems="center",
                ~justifyContent="space-between",
                ~paddingVertical=12.0,
                ~paddingHorizontal=8.0,
                ~borderBottomWidth=1.0,
                ~borderBottomColor=cSeparator,
                (),
              )}
              onPress={() => {
                onChangeProject(Some(p.id))
                setShowProjectSheet(_ => false)
              }}
            >
              <Text style={style(~flex=1.0, ~fontSize=15.0, ~color=cText, ())} numberOfLines=1>
                {React.string(p.name)}
              </Text>
              {task.projectId == Some(p.id) ? Icons.checkIcon(~size=18) : React.null}
            </TouchableOpacity>
          )
          ->React.array}
        </UiShared.BottomSheet>
      : React.null}

    {switch pickerMode {
    | Some(#prerequisite) =>
      <UiShared.TaskPickerSheet
        title="Add prerequisite"
        targetTaskId={task.id}
        mode=#prerequisite
        appState
        onPick={predId => onAddDependency(~predecessorId=predId, ~successorId=task.id, ~lagDays=0)}
        onClose={() => setPickerMode(_ => None)}
      />
    | Some(#dependent) =>
      <UiShared.TaskPickerSheet
        title="Add dependent"
        targetTaskId={task.id}
        mode=#dependent
        appState
        onPick={succId => onAddDependency(~predecessorId=task.id, ~successorId=succId, ~lagDays=0)}
        onClose={() => setPickerMode(_ => None)}
      />
    | None => React.null
    }}
  </View>
}
