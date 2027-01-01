// Plans & Projects screen — ReScript.
// Two segments (Plans | Projects) with done/total counts, task rows,
// rename/delete, and "Show in Graph".

open Types
open RN

type ppSegment =
  | PlansSegment
  | ProjectsSegment

type ppDetail =
  | ProjectDetail(string)
  | PlanDetail(string)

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
  ~flexDirection="row",
  ~alignItems="center",
  ~gap=4.0,
  ~backgroundColor=cAccent,
  ~borderRadius=4.0,
  ~paddingHorizontal=14.0,
  ~paddingVertical=9.0,
  (),
)

let primaryBtnTextStyle = style(~fontSize=14.0, ~fontWeight="600", ~color=cOnAccent, ())

let outlineBtnStyle = style(
  ~flexDirection="row",
  ~alignItems="center",
  ~gap=4.0,
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~paddingHorizontal=14.0,
  ~paddingVertical=9.0,
  (),
)

let outlineBtnTextStyle = style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())

let dangerBtnStyle = style(
  ~flexDirection="row",
  ~alignItems="center",
  ~borderWidth=1.0,
  ~borderColor=cDanger,
  ~borderRadius=4.0,
  ~paddingHorizontal=14.0,
  ~paddingVertical=9.0,
  (),
)

let dangerBtnTextStyle = style(~fontSize=14.0, ~fontWeight="500", ~color=cDanger, ())

let emptyBoxStyle = style(
  ~alignItems="center",
  ~paddingVertical=32.0,
  (),
)

@react.component
let make = (
  ~appState: AppState.t,
  ~calendarSystem: calendarSystem,
  ~segment: ppSegment,
  ~onChangeSegment: ppSegment => unit,
  ~detail: option<ppDetail>,
  ~onOpenDetail: option<ppDetail> => unit,
  ~onCreateProject: (~name: string, ~onSuccess: unit => unit) => unit,
  ~onRenameProject: (~project: project, ~name: string, ~onSuccess: unit => unit) => unit,
  ~onDeleteProject: (~projectId: string, ~onSuccess: unit => unit) => unit,
  ~onCreatePlan: (~name: string, ~onCreated: plan => unit) => unit,
  ~onDeletePlan: (~planId: string, ~onDeleted: unit => unit) => unit,
  ~onAdvanceState: task => unit,
  ~onOpenTask: task => unit,
  ~onOpenRowMenu: task => unit,
  ~onAddTaskForProject: option<string> => unit,
  ~onShowProjectInGraph: string => unit,
) => {
  let (newName, setNewName) = React.useState(() => "")
  let (showNewModal, setShowNewModal) = React.useState(() => false)

  let projects = Queries.sortedProjects(appState)->Array.filter(p => !p.archived)
  let plans = appState.plans

  let planStatusLabel = (ps: planStatus): string =>
    switch ps {
    | Draft => "Draft"
    | Active => "Active"
    | Completed => "Completed"
    | Archived => "Archived"
    }

  let renderTaskRow = (t: task) => {
    let blocking = UiShared.blockingPrereqs(t.id, appState)
    let blockedCount = Array.length(blocking)
    let overdue = UiShared.isTaskOverdue(t, ~today=appState.today)
    let done = Icons.normalizeUiState(t.status) == Done
    let dateText =
      t.scheduledDate->Option.map(d =>
        UiShared.formatShortDate(d, ~today=appState.today, ~system=calendarSystem)
      )

    <View
      key={t.id}
      style={style(
        ~flexDirection="row",
        ~alignItems="center",
        ~paddingVertical=6.0,
        ~borderBottomWidth=1.0,
        ~borderBottomColor=cSeparator,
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
        onPress={() => onOpenTask(t)}
      >
        <Text
          style={style(~fontSize=16.0, ~color=done ? cTextMuted : cText, ())}
          numberOfLines=2
        >
          {React.string(t.title)}
        </Text>
        {Option.isSome(dateText) || blockedCount > 0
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
              {blockedCount > 0
                ? <View style={style(~flexDirection="row", ~alignItems="center", ~gap=2.0, ())}>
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
        accessibilityLabel={`Actions for ${t.title}`}
        onPress={() => onOpenRowMenu(t)}
      >
        {Icons.moreIcon()}
      </TouchableOpacity>
    </View>
  }

  switch detail {
  | Some(ProjectDetail(pid)) =>
    switch projects->Array.find(p => p.id == pid) {
    | None =>
      <View style=emptyBoxStyle>
        <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
          {React.string("Project not found.")}
        </Text>
      </View>
    | Some(proj) =>
      let projTasks = appState.tasks->Array.filter(t => t.projectId == Some(proj.id))
      let doneCount =
        projTasks->Array.filter(t => Icons.normalizeUiState(t.status) == Done)->Array.length

      <View style={style(~backgroundColor=cBg, ~padding=16.0, ())}>
        <View
          style={style(
            ~flexDirection="row",
            ~alignItems="center",
            ~justifyContent="space-between",
            ~gap=8.0,
            ~marginBottom=12.0,
            (),
          )}
        >
          <Text
            style={style(~flex=1.0, ~fontSize=18.0, ~fontWeight="600", ~color=cText, ())}
            numberOfLines=2
          >
            {React.string(proj.name)}
          </Text>
          <Text style={style(~fontSize=13.0, ~color=cTextMuted, ())}>
            {React.string(`${Int.toString(doneCount)}/${Int.toString(Array.length(projTasks))}`)}
          </Text>
        </View>
        <View
          style={style(
            ~flexDirection="row",
            ~flexWrap="wrap",
            ~gap=8.0,
            ~marginBottom=16.0,
            (),
          )}
        >
          <TouchableOpacity
            style=primaryBtnStyle
            onPress={() => onAddTaskForProject(Some(proj.id))}
          >
            {Icons.plusIcon(~size=16)}
            <Text style=primaryBtnTextStyle> {React.string("Add task")} </Text>
          </TouchableOpacity>
          <TouchableOpacity
            style=outlineBtnStyle
            onPress={() => onShowProjectInGraph(proj.id)}
          >
            <Text style=outlineBtnTextStyle> {React.string("Show in Graph")} </Text>
          </TouchableOpacity>
        </View>
        {Array.length(projTasks) == 0
          ? <View style=emptyBoxStyle>
              <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
                {React.string("No tasks in this project yet.")}
              </Text>
            </View>
          : projTasks->Array.map(renderTaskRow)->React.array}
      </View>
    }

  | Some(PlanDetail(planId)) =>
    switch plans->Array.find(p => p.id == planId) {
    | None =>
      <View style=emptyBoxStyle>
        <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
          {React.string("Plan not found.")}
        </Text>
      </View>
    | Some(pl) =>
      let planTasks = appState.tasks->Array.filter(t => t.planId == Some(pl.id))
      let doneCount =
        planTasks->Array.filter(t => Icons.normalizeUiState(t.status) == Done)->Array.length
      let totalCount = pl.status == Draft ? Array.length(pl.steps) : Array.length(planTasks)

      <View style={style(~backgroundColor=cBg, ~padding=16.0, ())}>
        <View
          style={style(
            ~flexDirection="row",
            ~alignItems="center",
            ~justifyContent="space-between",
            ~gap=8.0,
            ~marginBottom=12.0,
            (),
          )}
        >
          <Text
            style={style(~flex=1.0, ~fontSize=18.0, ~fontWeight="600", ~color=cText, ())}
            numberOfLines=2
          >
            {React.string(pl.name)}
          </Text>
          <Text style={style(~fontSize=13.0, ~color=cTextMuted, ())}>
            {React.string(
              `${planStatusLabel(pl.status)} · ${Int.toString(doneCount)}/${Int.toString(totalCount)}`,
            )}
          </Text>
        </View>

        {if pl.status == Draft {
          if Array.length(pl.steps) == 0 {
            <View style=emptyBoxStyle>
              <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
                {React.string("No steps in this draft plan yet.")}
              </Text>
            </View>
          } else {
            <View>
              {pl.steps
              ->Array.mapWithIndex((step, idx) =>
                <View
                  key={step.id}
                  style={style(
                    ~flexDirection="row",
                    ~alignItems="center",
                    ~paddingVertical=10.0,
                    ~borderBottomWidth=1.0,
                    ~borderBottomColor=cSeparator,
                    (),
                  )}
                >
                  <Text
                    style={style(
                      ~fontSize=13.0,
                      ~color=cTextMuted,
                      ~marginRight=12.0,
                      (),
                    )}
                  >
                    {React.string(`${Int.toString(idx + 1)}.`)}
                  </Text>
                  <Text
                    style={style(~flex=1.0, ~fontSize=15.0, ~color=cText, ())}
                    numberOfLines=2
                  >
                    {React.string(step.title)}
                  </Text>
                </View>
              )
              ->React.array}
            </View>
          }
        } else if Array.length(planTasks) == 0 {
          <View style=emptyBoxStyle>
            <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
              {React.string("No tasks linked to this plan.")}
            </Text>
          </View>
        } else {
          planTasks->Array.map(renderTaskRow)->React.array
        }}

        <View style={style(~marginTop=16.0, ~alignItems="flex-start", ())}>
          <TouchableOpacity
            style=dangerBtnStyle
            onPress={() => onDeletePlan(~planId=pl.id, ~onDeleted=() => onOpenDetail(None))}
          >
            <Text style=dangerBtnTextStyle> {React.string("Delete plan")} </Text>
          </TouchableOpacity>
        </View>
      </View>
    }

  | None =>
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
            style={segBtnStyle(segment == PlansSegment)}
            onPress={() => onChangeSegment(PlansSegment)}
          >
            <Text style={segTextStyle(segment == PlansSegment)}> {React.string("Plans")} </Text>
          </TouchableOpacity>
          <TouchableOpacity
            style={segBtnStyle(segment == ProjectsSegment)}
            onPress={() => onChangeSegment(ProjectsSegment)}
          >
            <Text style={segTextStyle(segment == ProjectsSegment)}>
              {React.string("Projects")}
            </Text>
          </TouchableOpacity>
        </View>
      </View>

      <ScrollView
        style={style(~flex=1.0, ())}
        contentContainerStyle={style(~padding=16.0, ~paddingBottom=32.0, ())}
      >
        {switch segment {
        | ProjectsSegment =>
          if Array.length(projects) == 0 {
            <View style=emptyBoxStyle>
              <Text style={style(~fontSize=15.0, ~color=cTextMuted, ~marginBottom=16.0, ())}>
                {React.string("No projects yet")}
              </Text>
              <TouchableOpacity
                style=primaryBtnStyle
                onPress={() => {
                  setNewName(_ => "")
                  setShowNewModal(_ => true)
                }}
              >
                <Text style=primaryBtnTextStyle> {React.string("New project")} </Text>
              </TouchableOpacity>
            </View>
          } else {
            <View>
              {projects
              ->Array.map(p => {
                let tasks = appState.tasks->Array.filter(t => t.projectId == Some(p.id))
                let done =
                  tasks->Array.filter(t => Icons.normalizeUiState(t.status) == Done)->Array.length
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
                  onPress={() => onOpenDetail(Some(ProjectDetail(p.id)))}
                >
                  <Text
                    style={style(~flex=1.0, ~fontSize=16.0, ~color=cText, ())}
                    numberOfLines=1
                  >
                    {React.string(p.name)}
                  </Text>
                  <View style={style(~flexDirection="row", ~alignItems="center", ~gap=4.0, ())}>
                    <Text style={style(~fontSize=13.0, ~color=cTextMuted, ())}>
                      {React.string(
                        `${Int.toString(done)}/${Int.toString(Array.length(tasks))}`,
                      )}
                    </Text>
                    {Icons.chevronRightIcon()}
                  </View>
                </TouchableOpacity>
              })
              ->React.array}
              <View style={style(~marginTop=16.0, ~alignItems="flex-start", ())}>
                <TouchableOpacity
                  style=primaryBtnStyle
                  onPress={() => {
                    setNewName(_ => "")
                    setShowNewModal(_ => true)
                  }}
                >
                  <Text style=primaryBtnTextStyle> {React.string("New project")} </Text>
                </TouchableOpacity>
              </View>
            </View>
          }
        | PlansSegment =>
          if Array.length(plans) == 0 {
            <View style=emptyBoxStyle>
              <Text style={style(~fontSize=15.0, ~color=cTextMuted, ~marginBottom=16.0, ())}>
                {React.string("No plans yet")}
              </Text>
              <TouchableOpacity
                style=primaryBtnStyle
                onPress={() => {
                  setNewName(_ => "")
                  setShowNewModal(_ => true)
                }}
              >
                <Text style=primaryBtnTextStyle> {React.string("New plan")} </Text>
              </TouchableOpacity>
            </View>
          } else {
            <View>
              {plans
              ->Array.map(pl => {
                let tasks = appState.tasks->Array.filter(t => t.planId == Some(pl.id))
                let done =
                  tasks->Array.filter(t => Icons.normalizeUiState(t.status) == Done)->Array.length
                let total = pl.status == Draft ? Array.length(pl.steps) : Array.length(tasks)
                <TouchableOpacity
                  key={pl.id}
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
                  onPress={() => onOpenDetail(Some(PlanDetail(pl.id)))}
                >
                  <Text
                    style={style(~flex=1.0, ~fontSize=16.0, ~color=cText, ())}
                    numberOfLines=1
                  >
                    {React.string(pl.name)}
                  </Text>
                  <View style={style(~flexDirection="row", ~alignItems="center", ~gap=4.0, ())}>
                    <Text style={style(~fontSize=13.0, ~color=cTextMuted, ())}>
                      {React.string(
                        `${planStatusLabel(pl.status)} · ${Int.toString(done)}/${Int.toString(total)}`,
                      )}
                    </Text>
                    {Icons.chevronRightIcon()}
                  </View>
                </TouchableOpacity>
              })
              ->React.array}
              <View style={style(~marginTop=16.0, ~alignItems="flex-start", ())}>
                <TouchableOpacity
                  style=primaryBtnStyle
                  onPress={() => {
                    setNewName(_ => "")
                    setShowNewModal(_ => true)
                  }}
                >
                  <Text style=primaryBtnTextStyle> {React.string("New plan")} </Text>
                </TouchableOpacity>
              </View>
            </View>
          }
        }}
      </ScrollView>

      {showNewModal
        ? <UiShared.BottomSheet
            title={segment == ProjectsSegment ? "New project" : "New plan"}
            onClose={() => setShowNewModal(_ => false)}
          >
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
              autoFocus=true
              placeholder={segment == ProjectsSegment ? "Project name" : "Plan name"}
              placeholderTextColor=cTextMuted
              value=newName
              onChangeText={v => setNewName(_ => v)}
            />
            <View
              style={style(
                ~flexDirection="row",
                ~justifyContent="flex-end",
                ~gap=8.0,
                ~marginTop=12.0,
                (),
              )}
            >
              <TouchableOpacity
                style={style(~paddingVertical=10.0, ~paddingHorizontal=14.0, ())}
                onPress={() => setShowNewModal(_ => false)}
              >
                <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cTextMuted, ())}>
                  {React.string("Cancel")}
                </Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={style(
                  ~backgroundColor=cAccent,
                  ~borderRadius=4.0,
                  ~paddingVertical=10.0,
                  ~paddingHorizontal=14.0,
                  ~opacity=String.length(String.trim(newName)) == 0 ? 0.4 : 1.0,
                  (),
                )}
                disabled={String.length(String.trim(newName)) == 0}
                onPress={() => {
                  switch segment {
                  | ProjectsSegment =>
                    onCreateProject(~name=newName, ~onSuccess=() => setShowNewModal(_ => false))
                  | PlansSegment =>
                    onCreatePlan(~name=newName, ~onCreated=pl => {
                      setShowNewModal(_ => false)
                      onOpenDetail(Some(PlanDetail(pl.id)))
                    })
                  }
                }}
              >
                <Text style=primaryBtnTextStyle> {React.string("Create")} </Text>
              </TouchableOpacity>
            </View>
          </UiShared.BottomSheet>
        : React.null}
    </View>
  }
}
