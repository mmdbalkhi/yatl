// TaskDagView — dependency graph with layered native layout,
// selection highlight, bottom selection panel, and cycle-safe TaskPicker.

open Types
open RN

type nodePos = {
  task: task,
  x: int,
  y: int,
  layer: int,
}

type nodePosMapEntry = {x: int, y: int, layer: int}
type nodePosMap = Map.t<string, nodePosMapEntry>

let nodeWidth = 172
let nodeHeight = 62
let colGap = 24
let rowGap = 52
let padX = 28
let padY = 28

let computeTaskLayers = (
  tasks: array<task>,
  ~dependencies: array<dependency>,
): result<(array<nodePos>, int, int), domainError> =>
  Scheduling.computeTaskLayers(tasks, ~dependencies)->Result.map(layered => {
    let byLayer: Map.t<int, array<task>> = Map.make()
    let maxLayer = ref(0)
    layered->Array.forEach(((t, layer)) => {
      if layer > maxLayer.contents {
        maxLayer := layer
      }
      let bucket = switch Map.get(byLayer, layer) {
      | Some(arr) => arr
      | None =>
        let arr = []
        Map.set(byLayer, layer, arr)
        arr
      }
      Array.push(bucket, t)
    })

    let maxCols = ref(1)
    for l in 0 to maxLayer.contents {
      let c = Map.get(byLayer, l)->Option.mapOr(0, Array.length)
      if c > maxCols.contents {
        maxCols := c
      }
    }

    let totalW = padX * 2 + maxCols.contents * nodeWidth + (maxCols.contents - 1) * colGap
    let positions = []
    for l in 0 to maxLayer.contents {
      let bucket = Map.get(byLayer, l)->Option.getOr([])
      let rowW =
        Array.length(bucket) * nodeWidth +
        (Array.length(bucket) > 0 ? (Array.length(bucket) - 1) * colGap : 0)
      let startX = (totalW - rowW) / 2
      let y = padY + l * (nodeHeight + rowGap)
      bucket->Array.forEachWithIndex((t, cIdx) => {
        let x = startX + cIdx * (nodeWidth + colGap)
        Array.push(positions, {task: t, x, y, layer: l})
      })
    }

    let totalH = padY * 2 + (maxLayer.contents + 1) * nodeHeight + maxLayer.contents * rowGap
    (positions, totalW, totalH)
  })

let truncateLine = (s: string, maxLen: int): (string, option<string>) => {
  if String.length(s) <= maxLen {
    (s, None)
  } else {
    let l1 = String.slice(s, ~start=0, ~end=maxLen)
    let rest = String.trim(String.slice(s, ~start=maxLen, ~end=String.length(s)))
    let l2 =
      String.length(rest) > maxLen
        ? String.slice(rest, ~start=0, ~end=maxLen - 1) ++ "…"
        : rest
    (l1, Some(l2))
  }
}

let ctrlBtnStyle = style(
  ~minWidth=44.0,
  ~minHeight=40.0,
  ~paddingHorizontal=12.0,
  ~alignItems="center",
  ~justifyContent="center",
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  ~borderRadius=4.0,
  ~backgroundColor=cSurface,
  (),
)

let ctrlBtnTextStyle = style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())

let actionPrimaryStyle = style(
  ~paddingHorizontal=14.0,
  ~paddingVertical=9.0,
  ~borderRadius=4.0,
  ~backgroundColor=cAccent,
  (),
)

let actionOutlineStyle = style(
  ~paddingHorizontal=14.0,
  ~paddingVertical=9.0,
  ~borderRadius=4.0,
  ~borderWidth=1.0,
  ~borderColor=cBorder,
  (),
)

@react.component
let make = (
  ~appState: AppState.t,
  ~derivationsMap: Map.t<string, taskDerivation>,
  ~projectFilterId: option<string>,
  ~showUnconnected: bool,
  ~selectedTaskId: option<string>,
  ~onSelectTaskId: option<string> => unit,
  ~onAdvanceState: task => unit,
  ~onOpenTask: task => unit,
  ~onAddDependency: (~predecessorId: string, ~successorId: string, ~lagDays: int) => unit,
  ~onGoToTasks: unit => unit,
) => {
  let (zoom, setZoom) = React.useState(() => 1.0)
  let (pickerMode, setPickerMode) = React.useState(() => (None: option<[#prerequisite | #dependent]>))

  let projectTasks = switch projectFilterId {
  | None => appState.tasks
  | Some(pid) => appState.tasks->Array.filter(t => t.projectId == Some(pid))
  }

  let projIds = Set.make()
  projectTasks->Array.forEach(t => Set.add(projIds, t.id))

  let scopedDeps =
    appState.dependencies->Array.filter(d =>
      Set.has(projIds, d.predecessorId) && Set.has(projIds, d.successorId)
    )

  let connectedIds = Set.make()
  scopedDeps->Array.forEach(d => {
    Set.add(connectedIds, d.predecessorId)
    Set.add(connectedIds, d.successorId)
  })

  let visibleTasks = showUnconnected
    ? projectTasks
    : projectTasks->Array.filter(t => Set.has(connectedIds, t.id))

  let visibleIds = Set.make()
  visibleTasks->Array.forEach(t => Set.add(visibleIds, t.id))
  let visibleDeps =
    scopedDeps->Array.filter(d =>
      Set.has(visibleIds, d.predecessorId) && Set.has(visibleIds, d.successorId)
    )

  let layoutRes = computeTaskLayers(visibleTasks, ~dependencies=visibleDeps)

  let selectedTask = selectedTaskId->Option.flatMap(id => appState.tasks->Array.find(t => t.id == id))

  let neighborSet = Set.make()
  switch selectedTaskId {
  | Some(selId) =>
    Set.add(neighborSet, selId)
    visibleDeps->Array.forEach(d => {
      if d.predecessorId == selId {
        Set.add(neighborSet, d.successorId)
      } else if d.successorId == selId {
        Set.add(neighborSet, d.predecessorId)
      }
    })
  | None => ()
  }

  let drawNodes = (positions: array<nodePos>) => {
    let byLayer: Map.t<int, array<nodePos>> = Map.make()
    let maxLayer = ref(0)
    positions->Array.forEach(p => {
      if p.layer > maxLayer.contents {
        maxLayer := p.layer
      }
      let bucket = switch Map.get(byLayer, p.layer) {
      | Some(arr) => arr
      | None =>
        let arr = []
        Map.set(byLayer, p.layer, arr)
        arr
      }
      Array.push(bucket, p)
    })

    let layers =
      Array.fromInitializer(~length=maxLayer.contents + 1, l =>
        Map.get(byLayer, l)->Option.getOr([])
      )

    <View style={style(~alignItems="center", ())}>
      {layers
      ->Array.mapWithIndex((layerNodes, layerIdx) => {
        let cardW = 158.0 *. zoom
        let titleSize = 13.0 *. zoom
        <View key={Int.toString(layerIdx)} style={style(~alignItems="center", ())}>
          <View
            style={style(
              ~flexDirection="row",
              ~flexWrap="wrap",
              ~justifyContent="center",
              ~gap=12.0,
              (),
            )}
          >
            {layerNodes
            ->Array.map(pos => {
              let t = pos.task
              let isSel = selectedTaskId == Some(t.id)
              let drv = Map.get(derivationsMap, t.id)
              let isBlocked = drv->Option.mapOr(false, d => d.isBlocked)
              let blockedCount = Array.length(UiShared.blockingPrereqs(t.id, appState))
              let isOverdue = UiShared.isTaskOverdue(t, ~today=appState.today)
              let done = Icons.normalizeUiState(t.status) == Done
              let dimmed = Option.isSome(selectedTaskId) && !Set.has(neighborSet, t.id)
              let (line1, line2Opt) = truncateLine(t.title, 18)

              <TouchableOpacity
                key={t.id}
                activeOpacity=0.8
                style={style(
                  ~width=cardW,
                  ~minHeight=58.0,
                  ~flexDirection="row",
                  ~alignItems="center",
                  ~gap=6.0,
                  ~padding=8.0,
                  ~borderWidth=isSel ? 2.0 : 1.5,
                  ~borderColor=isSel ? cAccent : blockedCount > 0 || isBlocked ? cBlocked : cTextMuted,
                  ~borderStyle=blockedCount > 0 && !isSel ? "dashed" : "solid",
                  ~borderRadius=4.0,
                  ~backgroundColor=isSel ? cSelected : cSurface,
                  ~opacity=dimmed ? 0.3 : 1.0,
                  (),
                )}
                accessibilityLabel={t.title}
                onPress={() => onSelectTaskId(Some(t.id))}
              >
                <TouchableOpacity
                  style={style(
                    ~minWidth=28.0,
                    ~minHeight=32.0,
                    ~alignItems="center",
                    ~justifyContent="center",
                    (),
                  )}
                  accessibilityLabel={`Advance state of ${t.title}`}
                  onPress={() => onAdvanceState(t)}
                >
                  {Icons.stateGlyph(~status=t.status, ~size=18)}
                </TouchableOpacity>
                <View style={style(~flex=1.0, ())}>
                  <Text
                    style={style(
                      ~fontSize=titleSize,
                      ~fontWeight="500",
                      ~color=done ? cTextMuted : isOverdue ? cDanger : cText,
                      (),
                    )}
                    numberOfLines=1
                  >
                    {React.string(line1)}
                  </Text>
                  {switch line2Opt {
                  | Some(l2) =>
                    <Text
                      style={style(
                        ~fontSize=titleSize,
                        ~fontWeight="500",
                        ~color=done ? cTextMuted : cText,
                        (),
                      )}
                      numberOfLines=1
                    >
                      {React.string(l2)}
                    </Text>
                  | None => React.null
                  }}
                </View>
                {blockedCount > 0
                  ? <View style={style(~alignItems="center", ())}>
                      {Icons.blockedGlyph(~size=14)}
                      <Text style={style(~fontSize=10.0, ~color=cBlocked, ())}>
                        {React.string(Int.toString(blockedCount))}
                      </Text>
                    </View>
                  : React.null}
              </TouchableOpacity>
            })
            ->React.array}
          </View>
          {layerIdx < maxLayer.contents
            ? <View
                style={style(
                  ~width=2.0,
                  ~height=18.0,
                  ~backgroundColor=cBorder,
                  ~marginVertical=6.0,
                  (),
                )}
              />
            : React.null}
        </View>
      })
      ->React.array}
    </View>
  }

  let renderGraphView = () => {
    switch layoutRes {
    | Error(err) =>
      <View style={style(~alignItems="center", ~padding=32.0, ())}>
        <Text style={style(~fontSize=15.0, ~color=cTextMuted, ())}>
          {React.string(domainErrorToString(err))}
        </Text>
      </View>
    | Ok((positions, _totalW, _totalH)) =>
      if Array.length(positions) == 0 {
        <View style={style(~alignItems="center", ~padding=32.0, ())}>
          <Text style={style(~fontSize=15.0, ~color=cTextMuted, ~marginBottom=16.0, ())}>
            {React.string("No tasks in this graph")}
          </Text>
          <TouchableOpacity
            style=actionOutlineStyle
            onPress={() => onGoToTasks()}
          >
            <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())}>
              {React.string("Go to Tasks")}
            </Text>
          </TouchableOpacity>
        </View>
      } else {
        <ScrollView
          style={style(~flex=1.0, ())}
          contentContainerStyle={style(~padding=16.0, ())}
        >
          {drawNodes(positions)}
        </ScrollView>
      }
    }
  }

  <View style={style(~flex=1.0, ~backgroundColor=cBg, ())}>
    {renderGraphView()}

    <View
      style={style(
        ~flexDirection="row",
        ~justifyContent="center",
        ~gap=8.0,
        ~paddingVertical=8.0,
        ~paddingHorizontal=12.0,
        ~borderTopWidth=1.0,
        ~borderTopColor=cSeparator,
        (),
      )}
    >
      <TouchableOpacity
        style=ctrlBtnStyle
        accessibilityLabel="Zoom out"
        onPress={() => setZoom(z => Math.max(0.7, z *. 0.85))}
      >
        <Text style=ctrlBtnTextStyle> {React.string("−")} </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style=ctrlBtnStyle
        accessibilityLabel="Zoom in"
        onPress={() => setZoom(z => Math.min(1.5, z *. 1.15))}
      >
        <Text style=ctrlBtnTextStyle> {React.string("+")} </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style=ctrlBtnStyle
        onPress={() => setZoom(_ => 1.0)}
      >
        <Text style=ctrlBtnTextStyle> {React.string("Fit")} </Text>
      </TouchableOpacity>
    </View>

    {switch selectedTask {
    | Some(t) =>
      <View
        style={style(
          ~padding=12.0,
          ~borderTopWidth=1.0,
          ~borderTopColor=cSeparator,
          ~backgroundColor=cSurface,
          (),
        )}
      >
        <Text
          style={style(~fontSize=16.0, ~fontWeight="600", ~color=cText, ~marginBottom=8.0, ())}
          numberOfLines=2
        >
          {React.string(t.title)}
        </Text>
        <View
          style={style(
            ~flexDirection="row",
            ~flexWrap="wrap",
            ~gap=8.0,
            (),
          )}
        >
          <TouchableOpacity
            style=actionPrimaryStyle
            onPress={() => onOpenTask(t)}
          >
            <Text style={style(~fontSize=14.0, ~fontWeight="600", ~color=cOnAccent, ())}>
              {React.string("Open")}
            </Text>
          </TouchableOpacity>
          <TouchableOpacity
            style=actionOutlineStyle
            onPress={() => setPickerMode(_ => Some(#prerequisite))}
          >
            <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())}>
              {React.string("Add prerequisite")}
            </Text>
          </TouchableOpacity>
          <TouchableOpacity
            style=actionOutlineStyle
            onPress={() => setPickerMode(_ => Some(#dependent))}
          >
            <Text style={style(~fontSize=14.0, ~fontWeight="500", ~color=cAccent, ())}>
              {React.string("Add dependent")}
            </Text>
          </TouchableOpacity>
        </View>
      </View>
    | None => React.null
    }}

    {switch (selectedTask, pickerMode) {
    | (Some(t), Some(#prerequisite)) =>
      <UiShared.TaskPickerSheet
        title="Add prerequisite"
        targetTaskId={t.id}
        mode=#prerequisite
        appState
        onPick={predId => onAddDependency(~predecessorId=predId, ~successorId=t.id, ~lagDays=0)}
        onClose={() => setPickerMode(_ => None)}
      />
    | (Some(t), Some(#dependent)) =>
      <UiShared.TaskPickerSheet
        title="Add dependent"
        targetTaskId={t.id}
        mode=#dependent
        appState
        onPick={succId => onAddDependency(~predecessorId=t.id, ~successorId=succId, ~lagDays=0)}
        onClose={() => setPickerMode(_ => None)}
      />
    | _ => React.null
    }}
  </View>
}
