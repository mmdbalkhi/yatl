// mobile/src/MobileShell.res
// Minimal ReScript shell connecting React Native to the YATL Core via SQLiteBridge.
//
// Responsibilities:
//   1. Open SQLiteBridgeBridge (StorageBridge.Bridge implementation over SQLiteBridge).
//   2. Replay the workspace journal into SyncJournal.replayState (pure Core).
//   3. Expose reads (workspace summary) and writes (task create / state
//     transition) through the existing Core write path:
//        Commands.planCreateTask / planUpdateTask   (pure planners)
//        Codecs.encodeTask / encodeActivityEvent    (pure encoders)
//        SQLiteBridgeBridge.commitBatch                   (SQLiteBridge persistence)
//   4. Surface initialization and persistence errors explicitly.
//
// No React Native UI lives here — mobile/App.tsx renders diagnostics.
// No Core modules are modified.
//
// NOTE: Browser.generateId / Browser.nowMs are used here (crypto.randomUUID
// polyfilled by react-native-get-random-values + expo-crypto; Date.now works
// everywhere). A future milestone should extract these into a platform-
// agnostic module to avoid the mobile shell depending on Browser.res.

open Types
open SyncTypes



// --- Named result types (ReScript 12 does not allow inline record types
// in function signatures) ---

type workspaceSummary = {
  taskCount: int,
  projectCount: int,
  planCount: int,
  dependencyCount: int,
  workSessionCount: int,
}

// --- batchOp builder (StorageBridge.batchOp) ---
//
// Core's Codecs/Commands produce no batchOps; we build StorageBridge.batchOp
// values directly for SQLite. No Core modules are modified.

let toBridgePutKeyed = (
  store: string,
  key: string,
  value: JSON.t,
): StorageBridge.batchOp => {
  kind: "put",
  store,
  value: Some(value),
  key: Some(key),
}

let toBridgeDeleteKeyed = (
  store: string,
  key: string,
): StorageBridge.batchOp => {
  kind: "delete",
  store,
  key: Some(key),
  value: None,
}

// --- Next sequence ---
//
// Allocates the next monotonic sequence for the device from the replay
// state's observed vector (deviceId -> last sequence).

let nextSequence = (
  state: SyncJournal.replayState,
  deviceId: DeviceId.t,
): int => {
  let current =
    state.observedVector
    ->Dict.get(DeviceId.toString(deviceId))
    ->Option.getOr(0)
  current + 1
}

// --- Named result types ---

type initOk = {storage: SQLiteBridge.t, deviceId: DeviceId.t}

// --- Init ---
//
// Creates a device id (persisted in settings) and returns storage + deviceId.

let createAndPersistDevice = async (
  storage,
  ~staleDeviceId: option<string>=None,
): result<DeviceId.t, string> => {
  switch DeviceId.fromString(Browser.generateId()) {
  | Error(msg) => Error(msg)
  | Ok(id) =>
    let now = Browser.nowMs()
    let settingRec = SyncCodecs.encodeSyncSetting({
      key: "sync.localDeviceId",
      value: JSON.Encode.string(DeviceId.toString(id)),
    })
    let dev = SyncCodecs.encodeDevice({
      id,
      displayName: "This Device",
      createdAt: now,
      lastSeenAt: now,
      lastKnownSequence: 0,
      revokedAt: None,
      metadata: None,
    })
    let ops = [
      toBridgePutKeyed("settings", "sync.localDeviceId", settingRec),
      toBridgePutKeyed("devices", DeviceId.toString(id), dev),
    ]
    let ops = switch staleDeviceId {
    | Some(badId) => Array.concat([toBridgeDeleteKeyed("devices", badId)], ops)
    | None => ops
    }
    switch await SQLiteBridge.commitBatch(storage, ["settings", "devices"], ops) {
    | Error(e) => Error(e)
    | Ok(_) => Ok(id)
    }
  }
}

let ensureDevice = async (
  storage,
): result<DeviceId.t, string> => {
  switch await SQLiteBridge.getItem(storage, "settings", "sync.localDeviceId") {
  | Error(e) => Error(e)
  | Ok(Some(json)) =>
    switch SyncCodecs.decodeSyncSetting(json) {
    | Error(msg) => Error(msg)
    | Ok(setting) =>
      switch JSON.Decode.string(setting.value) {
      | None => Error("Stored device ID is not a string.")
      | Some(rawId) =>
        switch DeviceId.fromString(rawId) {
        | Ok(validId) => Ok(validId)
        | Error(err) =>
          // Self-heal a corrupted pre-fix localDeviceId when no operations exist yet.
          switch await SQLiteBridge.getAll(storage, "operations") {
          | Ok(ops) if Array.length(ops) == 0 =>
            await createAndPersistDevice(storage, ~staleDeviceId=Some(rawId))
          | _ => Error(err)
          }
        }
      }
    }
  | Ok(None) => await createAndPersistDevice(storage)
  }
}

let init = async (_: unit): result<initOk, string> => {
  switch await SQLiteBridge.openStore() {
  | Error(e) => Error(`Storage open failed: ${e}`)
  | Ok(storage) =>
    switch await ensureDevice(storage) {
    | Error(e) => Error(`Device ensure failed: ${e}`)
    | Ok(deviceId) => Ok({storage, deviceId})
    }
  }
}

// --- Replay (pure Core) ---
//
// Loads the append-only operation journal from SQLiteBridge and replays it through
// SyncJournal.restoreFromSnapshotOrReplay. No IndexedDB involved.

let replayWorkspace = async (
  storage,
): result<SyncJournal.replayState, string> => {
  switch await SQLiteBridge.getAll(storage, "operations") {
  | Error(e) => Error(e)
  | Ok(rows) =>
    let operations = []
    let decodeErr = ref(None)
    rows->Array.forEach(((key, json)) => {
      if Option.isNone(decodeErr.contents) {
        switch SyncCodecs.decodeJournalOperation(json) {
        | Ok(op) => Array.push(operations, op)
        | Error(msg) => decodeErr := Some(`Decode failed for operation "${key}": ${msg}`)
        }
      }
    })
    switch decodeErr.contents {
    | Some(err) => Error(err)
    | None =>
      operations->Array.sort((a, b) => OperationId.compare(a.id, b.id))
      let report = SyncJournal.restoreFromSnapshotOrReplay(~snapshot=None, ~operations)
      Ok(report.state)
    }
  }
}

let appStateFromReplay = (
  state: SyncJournal.replayState,
  today: dateOnly,
): AppState.t => {
  {
    tasks: SyncJournal.liveTasks(state),
    projects: SyncJournal.liveProjects(state),
    plans: SyncJournal.livePlans(state),
    dependencies: SyncJournal.liveDependencies(state),
    workSessions: SyncJournal.liveWorkSessions(state),
    activityEvents: [],
    today,
  }
}

let workspaceSummary = (
  state: SyncJournal.replayState,
): workspaceSummary => {
  {
    taskCount: SyncJournal.liveTasks(state)->Array.length,
    projectCount: SyncJournal.liveProjects(state)->Array.length,
    planCount: SyncJournal.livePlans(state)->Array.length,
    dependencyCount: SyncJournal.liveDependencies(state)->Array.length,
    workSessionCount: SyncJournal.liveWorkSessions(state)->Array.length,
  }
}

// --- Get appState for UI components ---
//
// Replays the workspace and materializes AppState.t for consumption by
// ReScript UI components (CalendarView, TaskListView, etc.).

let getAppState = async (
  storage,
  today: dateOnly,
): result<AppState.t, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) => Ok(appStateFromReplay(state, today))
  }
}

// --- Task creation ---
//
// Commands.planCreateTask (pure) → Codecs.encodeTask/Event → SQLiteBridgeBridge.commitBatch.
// The journal operation and materialized row write happen in one SQLiteBridge transaction.

let createTask = async (
  storage,
  deviceId: DeviceId.t,
  ~title: string,
  ~description: string,
  ~priority: priority,
  ~projectId: option<string>,
  ~scheduledDate: option<dateOnly>,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    let position = Position.defaultPosition
    let containerKey = taskContainerKey(scheduledDate)

    switch Commands.planCreateTask(
      appState,
      ~taskId=Browser.generateId(),
      ~eventId=Browser.generateId(),
      ~title,
      ~description,
      ~projectId,
      ~status=Todo,
      ~priority,
      ~scheduledDate,
      ~dueDate=None,
      ~estimatedMinutes=None,
      ~tags=[],
      ~checklist=[],
      ~recurrence=NoRepeat,
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      let opId = switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(id) => Ok(id)
      }
      switch opId {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityCreate({
            entityKind: TaskEntity,
            entityId: mutation.task.id,
            data: Codecs.encodeTask(mutation.task),
            position: Some(position),
            containerKey: Some(containerKey),
          }),
          unknownFields: None,
        }
        let stateOps = [
          toBridgePutKeyed(
            "tasks",
            mutation.task.id,
            Codecs.encodeTask(mutation.task),
          ),
          toBridgePutKeyed(
            "activityEvents",
            mutation.event.id,
            Codecs.encodeActivityEvent(mutation.event),
          ),
        ]
        let journalOp = toBridgePutKeyed(
          "operations",
          OperationId.toString(op.id),
          SyncCodecs.encodeJournalOperation(op),
        )
        switch await SQLiteBridge.commitBatch(
          storage,
          ["operations", "tasks", "activityEvents"],
          [journalOp]->Array.concat(stateOps),
        ) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(())
        }
      }
    }
  }
}

// --- Task state transition ---

let transitionTaskStatus = async (
  storage,
  deviceId: DeviceId.t,
  ~taskId: string,
  ~nextStatus: taskStatus,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Map.get(state.tasks, taskId) {
    | None => Error(`Task ${taskId} not found.`)
    | Some(prevTask) =>
      let patch: Task.updateTaskInput = {
        ...Task.emptyPatch,
        status: Some(nextStatus),
      }
      switch Commands.planUpdateTask(
        appState,
        ~taskId,
        ~eventId=Browser.generateId(),
        ~patch,
        ~now,
      ) {
      | Error(domainErr) => Error(domainErrorToString(domainErr))
      | Ok(mutation) =>
        let opId = switch OperationId.make(~deviceId, ~sequence=seq) {
        | Error(e) => Error(e)
        | Ok(id) => Ok(id)
        }
        switch opId {
        | Error(e) => Error(e)
        | Ok(opId) =>
          let patchDiff = SyncJournal.diffTaskPatch(prevTask, mutation.task)
          let op: journalOperation = {
            id: opId,
            deviceId,
            sequence: seq,
            protocolVersion: currentProtocolVersion,
            schemaVersion: currentSyncSchemaVersion,
            timestamp: now,
            causalContext,
            payload: EntityUpdate({
              entityKind: TaskEntity,
              entityId: mutation.task.id,
              patch: TaskPatch(patchDiff),
            }),
            unknownFields: None,
          }
          let materialized =
            SyncJournal.applyTaskPatch(prevTask, patchDiff, ~updatedAt=mutation.task.updatedAt)
          let stateOps = [
            toBridgePutKeyed(
              "tasks",
              mutation.task.id,
              Codecs.encodeTask(materialized),
            ),
            toBridgePutKeyed(
              "activityEvents",
              mutation.event.id,
              Codecs.encodeActivityEvent(mutation.event),
            ),
          ]
          let journalOp = toBridgePutKeyed(
            "operations",
            OperationId.toString(op.id),
            SyncCodecs.encodeJournalOperation(op),
          )
          switch await SQLiteBridge.commitBatch(
            storage,
            ["operations", "tasks", "activityEvents"],
            [journalOp]->Array.concat(stateOps),
          ) {
          | Error(e) => Error(e)
          | Ok(_) => Ok(())
          }
        }
      }
    }
  }

}

// --- Task update (title / description / project / date) ---
//
// Commands.planUpdateTask (pure) → Codecs.encodeTask/Event → SQLiteBridgeBridge.commitBatch.

let updateTask = async (
  storage,
  deviceId: DeviceId.t,
  ~taskId: string,
  ~title: option<string>,
  ~description: option<string>,
  ~projectId: option<Null.t<string>>,
  ~scheduledDate: option<Null.t<dateOnly>>,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Map.get(state.tasks, taskId) {
    | None => Error(`Task ${taskId} not found.`)
    | Some(prevTask) =>
      let patch: Task.updateTaskInput = {
        ...Task.emptyPatch,
        title,
        description,
        projectId: projectId->Option.map(Null.toOption),
        scheduledDate: scheduledDate->Option.map(Null.toOption),
      }
      switch Commands.planUpdateTask(
        appState,
        ~taskId,
        ~eventId=Browser.generateId(),
        ~patch,
        ~now,
      ) {
      | Error(domainErr) => Error(domainErrorToString(domainErr))
      | Ok(mutation) =>
        let opId = switch OperationId.make(~deviceId, ~sequence=seq) {
        | Error(e) => Error(e)
        | Ok(id) => Ok(id)
        }
        switch opId {
        | Error(e) => Error(e)
        | Ok(opId) =>
          let patchDiff = SyncJournal.diffTaskPatch(prevTask, mutation.task)
          let op: journalOperation = {
            id: opId,
            deviceId,
            sequence: seq,
            protocolVersion: currentProtocolVersion,
            schemaVersion: currentSyncSchemaVersion,
            timestamp: now,
            causalContext,
            payload: EntityUpdate({
              entityKind: TaskEntity,
              entityId: mutation.task.id,
              patch: TaskPatch(patchDiff),
            }),
            unknownFields: None,
          }
          let materialized =
            SyncJournal.applyTaskPatch(prevTask, patchDiff, ~updatedAt=mutation.task.updatedAt)
          let stateOps = [
            toBridgePutKeyed(
              "tasks",
              mutation.task.id,
              Codecs.encodeTask(materialized),
            ),
            toBridgePutKeyed(
              "activityEvents",
              mutation.event.id,
              Codecs.encodeActivityEvent(mutation.event),
            ),
          ]
          let journalOp = toBridgePutKeyed(
            "operations",
            OperationId.toString(op.id),
            SyncCodecs.encodeJournalOperation(op),
          )
          switch await SQLiteBridge.commitBatch(
            storage,
            ["operations", "tasks", "activityEvents"],
            [journalOp]->Array.concat(stateOps),
          ) {
          | Error(e) => Error(e)
          | Ok(_) => Ok(())
          }
        }
      }
    }
  }
}

// --- Add dependency ---
//
// Commands.planAddDependency (pure) → Codecs.encodeJournalOperation → SQLiteBridgeBridge.commitBatch.
// Returns domainError (e.g. DependencyCycle) if the link would create a loop.

let addDependency = async (
  storage,
  deviceId: DeviceId.t,
  ~predecessorId: string,
  ~successorId: string,
  ~lagDays: int,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planAddDependency(
      appState,
      ~predecessorId,
      ~successorId,
      ~lagDays,
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      let opId = switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(id) => Ok(id)
      }
      switch opId {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityCreate({
            entityKind: DependencyEntity,
            entityId: mutation.dependency.id,
            data: Codecs.encodeDependency(mutation.dependency),
            position: None,
            containerKey: None,
          }),
          unknownFields: None,
        }
        let stateOps = [
          toBridgePutKeyed(
            "dependencies",
            mutation.dependency.id,
            Codecs.encodeDependency(mutation.dependency),
          ),
          toBridgePutKeyed(
            "activityEvents",
            mutation.event.id,
            Codecs.encodeActivityEvent(mutation.event),
          ),
        ]
        let journalOp = toBridgePutKeyed(
          "operations",
          OperationId.toString(op.id),
          SyncCodecs.encodeJournalOperation(op),
        )
        switch await SQLiteBridge.commitBatch(
          storage,
          ["operations", "dependencies", "activityEvents"],
          [journalOp]->Array.concat(stateOps),
        ) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(())
        }
      }
    }
  }
}

// --- Remove dependency ---
//
// Commands.planRemoveDependency (pure) → Codecs.encodeJournalOperation → SQLiteBridgeBridge.commitBatch.

let removeDependency = async (
  storage,
  deviceId: DeviceId.t,
  ~dependencyId: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planRemoveDependency(
      appState,
      ~dependencyId,
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      let opId = switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(id) => Ok(id)
      }
      switch opId {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityDelete({
            entityKind: DependencyEntity,
            entityId: dependencyId,
            reason: None,
          }),
          unknownFields: None,
        }
        let stateOps = [
          toBridgeDeleteKeyed("dependencies", dependencyId),
          toBridgePutKeyed(
            "activityEvents",
            mutation.event.id,
            Codecs.encodeActivityEvent(mutation.event),
          ),
        ]
        let journalOp = toBridgePutKeyed(
          "operations",
          OperationId.toString(op.id),
          SyncCodecs.encodeJournalOperation(op),
        )
        switch await SQLiteBridge.commitBatch(
          storage,
          ["operations", "dependencies", "activityEvents"],
          [journalOp]->Array.concat(stateOps),
        ) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(())
        }
      }
    }
  }
}

// --- Delete task ---
//
// Commands.planDeleteTask (pure) → removes task + its dependencies → SQLiteBridgeBridge.commitBatch.

let deleteTask = async (
  storage,
  deviceId: DeviceId.t,
  ~taskId: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planDeleteTask(
      appState,
      ~taskId,
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      let opId = switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(id) => Ok(id)
      }
      switch opId {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityDelete({
            entityKind: TaskEntity,
            entityId: taskId,
            reason: None,
          }),
          unknownFields: None,
        }
        let depOps =
          mutation.removedDependencyIds
          ->Array.map(depId => toBridgeDeleteKeyed("dependencies", depId))
        let stateOps =
          [
            toBridgeDeleteKeyed("tasks", taskId),
            toBridgePutKeyed(
              "activityEvents",
              mutation.event.id,
              Codecs.encodeActivityEvent(mutation.event),
            ),
          ]
          ->Array.concat(depOps)
        let journalOp = toBridgePutKeyed(
          "operations",
          OperationId.toString(op.id),
          SyncCodecs.encodeJournalOperation(op),
        )
        switch await SQLiteBridge.commitBatch(
          storage,
          ["operations", "tasks", "dependencies", "activityEvents"],
          [journalOp]->Array.concat(stateOps),
        ) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(())
        }
      }
    }
  }
}

// --- Settings read/write ---
//
// Stores simple string settings (theme, calendarSystem, weekStart) in the
// "settings" SQLite store as JSON-encoded strings. Read via getSetting, written
// via setSetting. No Core modules are modified.

let getSetting = async (
  storage,
  ~key: string,
): result<option<string>, string> => {
  switch await SQLiteBridge.getAll(storage, "settings") {
  | Error(e) => Error(e)
  | Ok(rows) =>
    let found =
      rows->Array.filterMap((kv) =>
        switch kv {
        | (kk, vv) if kk == key =>
          switch vv {
          | JSON.String(s) => Some(s)
          | _ => None
          }
        | _ => None
        }
      )
    Ok(Array.get(found, 0))
  }
}

let setSetting = async (
  storage,
  ~key: string,
  ~value: string,
): result<unit, string> => {
  switch await SQLiteBridge.commitBatch(
    storage,
    ["settings"],
    [toBridgePutKeyed("settings", key, JSON.Encode.string(value))],
  ) {
  | Error(e) => Error(e)
  | Ok(_) => Ok(())
  }
}

// --- Theme settings ---

let getThemeSetting = async (
  storage,
): result<option<string>, string> => {
  await getSetting(storage, ~key="theme")
}

let setThemeSetting = async (
  storage,
  ~theme: string,
): result<unit, string> => {
  await setSetting(storage, ~key="theme", ~value=theme)
}

// --- Calendar system settings ---

let getCalendarSystemSetting = async (
  storage,
): result<option<string>, string> => {
  await getSetting(storage, ~key="calendarSystem")
}

let setCalendarSystemSetting = async (
  storage,
  ~system: string,
): result<unit, string> => {
  await setSetting(storage, ~key="calendarSystem", ~value=system)
}

// --- Week start settings ---

let getWeekStartSetting = async (
  storage,
): result<option<string>, string> => {
  await getSetting(storage, ~key="weekStart")
}

let setWeekStartSetting = async (
  storage,
  ~weekStart: string,
): result<unit, string> => {
  await setSetting(storage, ~key="weekStart", ~value=weekStart)
}

// --- Projects, Plans & Work Sessions ---

let createProject = async (
  storage,
  deviceId: DeviceId.t,
  ~name: string,
  ~color: string,
  ~now: Types.timestamp,
): result<project, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planCreateProject(
      ~projectId=Browser.generateId(),
      ~eventId=Browser.generateId(),
      ~name,
      ~color,
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityCreate({
            entityKind: ProjectEntity,
            entityId: mutation.project.id,
            data: Codecs.encodeProject(mutation.project),
            position: None,
            containerKey: None,
          }),
          unknownFields: None,
        }
        let ops = [
          toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)),
          toBridgePutKeyed("projects", mutation.project.id, Codecs.encodeProject(mutation.project)),
          toBridgePutKeyed("activityEvents", mutation.event.id, Codecs.encodeActivityEvent(mutation.event)),
        ]
        switch await SQLiteBridge.commitBatch(storage, ["operations", "projects", "activityEvents"], ops) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(mutation.project)
        }
      }
    }
  }
}

let renameProject = async (
  storage,
  deviceId: DeviceId.t,
  ~projectId: string,
  ~name: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Map.get(state.projects, projectId) {
    | None => Error(`Project ${projectId} not found.`)
    | Some(prevProj) =>
      switch Commands.planUpdateProject(
        appState,
        ~projectId,
        ~eventId=Browser.generateId(),
        ~name,
        ~description=prevProj.description,
        ~color=prevProj.color,
        ~archived=prevProj.archived,
        ~now,
      ) {
      | Error(domainErr) => Error(domainErrorToString(domainErr))
      | Ok(mutation) =>
        switch OperationId.make(~deviceId, ~sequence=seq) {
        | Error(e) => Error(e)
        | Ok(opId) =>
          let patchDiff = SyncJournal.diffProjectPatch(prevProj, mutation.project)
          let op: journalOperation = {
            id: opId,
            deviceId,
            sequence: seq,
            protocolVersion: currentProtocolVersion,
            schemaVersion: currentSyncSchemaVersion,
            timestamp: now,
            causalContext,
            payload: EntityUpdate({
              entityKind: ProjectEntity,
              entityId: mutation.project.id,
              patch: ProjectPatch(patchDiff),
            }),
            unknownFields: None,
          }
          let ops = [
            toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)),
            toBridgePutKeyed("projects", mutation.project.id, Codecs.encodeProject(mutation.project)),
            toBridgePutKeyed("activityEvents", mutation.event.id, Codecs.encodeActivityEvent(mutation.event)),
          ]
          switch await SQLiteBridge.commitBatch(storage, ["operations", "projects", "activityEvents"], ops) {
          | Error(e) => Error(e)
          | Ok(_) => Ok(())
          }
        }
      }
    }
  }
}

let deleteProject = async (
  storage,
  deviceId: DeviceId.t,
  ~projectId: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let baseSeq = nextSequence(state, deviceId)
    switch Commands.planDeleteProject(
      appState,
      ~projectId,
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      let batchOps = []
      let seqRef = ref(baseSeq)
      let errRef = ref(None)
      mutation.unlinkedTasks->Array.forEach(unlinked => {
        if Option.isNone(errRef.contents) {
          switch Map.get(state.tasks, unlinked.id) {
          | None => ()
          | Some(prevTask) =>
            let s = seqRef.contents
            seqRef := s + 1
            switch OperationId.make(~deviceId, ~sequence=s) {
            | Error(e) => errRef := Some(e)
            | Ok(opId) =>
              let op: journalOperation = {
                id: opId,
                deviceId,
                sequence: s,
                protocolVersion: currentProtocolVersion,
                schemaVersion: currentSyncSchemaVersion,
                timestamp: now,
                causalContext,
                payload: EntityUpdate({
                  entityKind: TaskEntity,
                  entityId: unlinked.id,
                  patch: TaskPatch(SyncJournal.diffTaskPatch(prevTask, unlinked)),
                }),
                unknownFields: None,
              }
              Array.push(batchOps, toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)))
              Array.push(batchOps, toBridgePutKeyed("tasks", unlinked.id, Codecs.encodeTask(unlinked)))
            }
          }
        }
      })
      switch errRef.contents {
      | Some(e) => Error(e)
      | None =>
        switch OperationId.make(~deviceId, ~sequence=seqRef.contents) {
        | Error(e) => Error(e)
        | Ok(opId) =>
          let op: journalOperation = {
            id: opId,
            deviceId,
            sequence: seqRef.contents,
            protocolVersion: currentProtocolVersion,
            schemaVersion: currentSyncSchemaVersion,
            timestamp: now,
            causalContext,
            payload: EntityDelete({
              entityKind: ProjectEntity,
              entityId: projectId,
              reason: None,
            }),
            unknownFields: None,
          }
          Array.push(batchOps, toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)))
          Array.push(batchOps, toBridgeDeleteKeyed("projects", projectId))
          Array.push(batchOps, toBridgePutKeyed("activityEvents", mutation.event.id, Codecs.encodeActivityEvent(mutation.event)))
          switch await SQLiteBridge.commitBatch(storage, ["operations", "projects", "tasks", "activityEvents"], batchOps) {
          | Error(e) => Error(e)
          | Ok(_) => Ok(())
          }
        }
      }
    }
  }
}

let createPlan = async (
  storage,
  deviceId: DeviceId.t,
  ~name: string,
  ~projectId: option<string>,
  ~now: Types.timestamp,
): result<plan, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planCreatePlan(
      ~planId=Browser.generateId(),
      ~projectId,
      ~name,
      ~description="",
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityCreate({
            entityKind: PlanEntity,
            entityId: mutation.plan.id,
            data: Codecs.encodePlan(mutation.plan),
            position: None,
            containerKey: None,
          }),
          unknownFields: None,
        }
        let ops = [
          toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)),
          toBridgePutKeyed("plans", mutation.plan.id, Codecs.encodePlan(mutation.plan)),
          toBridgePutKeyed("activityEvents", mutation.event.id, Codecs.encodeActivityEvent(mutation.event)),
        ]
        switch await SQLiteBridge.commitBatch(storage, ["operations", "plans", "activityEvents"], ops) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(mutation.plan)
        }
      }
    }
  }
}

let deletePlan = async (
  storage,
  deviceId: DeviceId.t,
  ~planId: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planDeletePlan(
      appState,
      ~planId,
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityDelete({
            entityKind: PlanEntity,
            entityId: planId,
            reason: None,
          }),
          unknownFields: None,
        }
        let ops = [
          toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)),
          toBridgeDeleteKeyed("plans", planId),
          toBridgePutKeyed("activityEvents", mutation.event.id, Codecs.encodeActivityEvent(mutation.event)),
        ]
        switch await SQLiteBridge.commitBatch(storage, ["operations", "plans", "activityEvents"], ops) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(())
        }
      }
    }
  }
}

let logWorkSession = async (
  storage,
  deviceId: DeviceId.t,
  ~taskId: string,
  ~startedAt: Types.timestamp,
  ~endedAt: Types.timestamp,
  ~note: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, DateOnly.fromLocalTimestamp(now))
    let causalContext = state.observedVector
    let seq = nextSequence(state, deviceId)
    switch Commands.planLogWorkSession(
      appState,
      ~sessionId=Browser.generateId(),
      ~taskId,
      ~startedAt,
      ~endedAt,
      ~note,
      ~eventId=Browser.generateId(),
      ~now,
    ) {
    | Error(domainErr) => Error(domainErrorToString(domainErr))
    | Ok(mutation) =>
      switch OperationId.make(~deviceId, ~sequence=seq) {
      | Error(e) => Error(e)
      | Ok(opId) =>
        let op: journalOperation = {
          id: opId,
          deviceId,
          sequence: seq,
          protocolVersion: currentProtocolVersion,
          schemaVersion: currentSyncSchemaVersion,
          timestamp: now,
          causalContext,
          payload: EntityCreate({
            entityKind: WorkSessionEntity,
            entityId: mutation.session.id,
            data: Codecs.encodeWorkSession(mutation.session),
            position: None,
            containerKey: None,
          }),
          unknownFields: None,
        }
        let ops = [
          toBridgePutKeyed("operations", OperationId.toString(op.id), SyncCodecs.encodeJournalOperation(op)),
          toBridgePutKeyed("workSessions", mutation.session.id, Codecs.encodeWorkSession(mutation.session)),
          toBridgePutKeyed("activityEvents", mutation.event.id, Codecs.encodeActivityEvent(mutation.event)),
        ]
        switch await SQLiteBridge.commitBatch(storage, ["operations", "workSessions", "activityEvents"], ops) {
        | Error(e) => Error(e)
        | Ok(_) => Ok(())
        }
      }
    }
  }
}

// --- Pomodoro & Device settings ---

let getPomodoroMinutesSetting = async (storage): result<option<string>, string> =>
  await getSetting(storage, ~key="pomodoroMinutes")

let setPomodoroMinutesSetting = async (storage, ~minutes: string): result<unit, string> =>
  await setSetting(storage, ~key="pomodoroMinutes", ~value=minutes)

let getPomodoroModeSetting = async (storage): result<option<string>, string> =>
  await getSetting(storage, ~key="pomodoroMode")

let setPomodoroModeSetting = async (storage, ~mode: string): result<unit, string> =>
  await setSetting(storage, ~key="pomodoroMode", ~value=mode)

let getPomodoroAlertSetting = async (storage): result<option<string>, string> =>
  await getSetting(storage, ~key="pomodoroAlert")

let setPomodoroAlertSetting = async (storage, ~enabled: string): result<unit, string> =>
  await setSetting(storage, ~key="pomodoroAlert", ~value=enabled)

let getWebDavSetting = async (storage): result<option<string>, string> =>
  await getSetting(storage, ~key="sync.mobileWebdav")

let setWebDavSetting = async (storage, ~configJson: string): result<unit, string> =>
  await setSetting(storage, ~key="sync.mobileWebdav", ~value=configJson)

type localDeviceInfo = {
  id: string,
  displayName: string,
}

let getLocalDeviceInfo = async (storage, deviceId: DeviceId.t): result<localDeviceInfo, string> => {
  let idStr = DeviceId.toString(deviceId)
  switch await SQLiteBridge.getItem(storage, "devices", idStr) {
  | Error(e) => Error(e)
  | Ok(Some(json)) =>
    switch SyncCodecs.decodeDevice(json) {
    | Ok(dev) => Ok({id: idStr, displayName: dev.displayName})
    | Error(_) => Ok({id: idStr, displayName: "This Device"})
    }
  | Ok(None) => Ok({id: idStr, displayName: "This Device"})
  }
}

let renameLocalDevice = async (
  storage,
  deviceId: DeviceId.t,
  ~displayName: string,
  ~now: Types.timestamp,
): result<unit, string> => {
  let clean = String.trim(displayName)
  if String.length(clean) == 0 {
    Error("Device name cannot be empty.")
  } else {
    let idStr = DeviceId.toString(deviceId)
    let createdAt = switch await SQLiteBridge.getItem(storage, "devices", idStr) {
    | Ok(Some(json)) =>
      switch SyncCodecs.decodeDevice(json) {
      | Ok(dev) => dev.createdAt
      | Error(_) => now
      }
    | _ => now
    }
    let dev = SyncCodecs.encodeDevice({
      id: deviceId,
      displayName: clean,
      createdAt,
      lastSeenAt: now,
      lastKnownSequence: 0,
      revokedAt: None,
      metadata: None,
    })
    switch await SQLiteBridge.commitBatch(storage, ["devices"], [toBridgePutKeyed("devices", idStr, dev)]) {
    | Error(e) => Error(e)
    | Ok(_) => Ok(())
    }
  }
}

let exportWorkspaceJson = async (storage, today: dateOnly): result<string, string> => {
  switch await replayWorkspace(storage) {
  | Error(e) => Error(e)
  | Ok(state) =>
    let appState = appStateFromReplay(state, today)
    let payload = JSON.Encode.object(
      Dict.fromArray([
        ("exportedAt", JSON.Encode.float(Browser.nowMs())),
        ("tasks", JSON.Encode.array(appState.tasks->Array.map(Codecs.encodeTask))),
        ("projects", JSON.Encode.array(appState.projects->Array.map(Codecs.encodeProject))),
        ("plans", JSON.Encode.array(appState.plans->Array.map(Codecs.encodePlan))),
        ("dependencies", JSON.Encode.array(appState.dependencies->Array.map(Codecs.encodeDependency))),
        ("workSessions", JSON.Encode.array(appState.workSessions->Array.map(Codecs.encodeWorkSession))),
      ]),
    )
    Ok(JSON.stringify(payload, ~space=2))
  }
}

// --- WebDAV Sync (wire-compatible with Web v1 /takt/ layout) ---

type webdavSyncReport = {
  pulledOps: int,
  pushedOps: int,
  totalOps: int,
}

let makeWebDavAdapter = (
  ~baseUrl: string,
  ~username: string,
  ~password: string,
  ~rootPath: string,
): result<SyncProvider.adapter, string> => {
  let cleanRoot = String.length(String.trim(rootPath)) == 0 ? "/takt" : rootPath
  WebDAVProvider.create(
    ~config={
      providerId: "mobile-webdav",
      baseUrl,
      username,
      password,
      rootPath: cleanRoot,
      requireHttps: true,
      allowInsecureHttpForTests: false,
      conditionalUpdateFallback: WebDAVProvider.VerifyThenWrite,
    },
  )->Result.map(WebDAVProvider.asAdapter)
}

let testWebDavConnection = async (
  ~baseUrl: string,
  ~username: string,
  ~password: string,
  ~rootPath: string,
): result<unit, string> => {
  switch makeWebDavAdapter(~baseUrl, ~username, ~password, ~rootPath) {
  | Error(e) => Error(e)
  | Ok(adapter) =>
    switch await adapter.healthCheck() {
    | Ok() => Ok(())
    | Error(err) => Error(SyncProvider.providerErrorToMessage(err))
    }
  }
}

let loadAllJournalOps = async (storage): result<array<journalOperation>, string> => {
  switch await SQLiteBridge.getAll(storage, "operations") {
  | Error(e) => Error(e)
  | Ok(rows) =>
    let ops = []
    let err = ref(None)
    rows->Array.forEach(((key, json)) => {
      if Option.isNone(err.contents) {
        switch SyncCodecs.decodeJournalOperation(json) {
        | Ok(op) => Array.push(ops, op)
        | Error(msg) => err := Some(`Decode failed for "${key}": ${msg}`)
        }
      }
    })
    switch err.contents {
    | Some(e) => Error(e)
    | None =>
      ops->Array.sort((a, b) => OperationId.compare(a.id, b.id))
      Ok(ops)
    }
  }
}

let syncWebDavNow = async (
  storage,
  _deviceId: DeviceId.t,
  ~baseUrl: string,
  ~username: string,
  ~password: string,
  ~rootPath: string,
  ~now: Types.timestamp,
): result<webdavSyncReport, string> => {
  switch makeWebDavAdapter(~baseUrl, ~username, ~password, ~rootPath) {
  | Error(e) => Error(e)
  | Ok(adapter) =>
    switch await loadAllJournalOps(storage) {
    | Error(e) => Error(e)
    | Ok(localOps) =>
      let existingOpIds = Set.make()
      let localVec = ref(SyncCausality.VersionVector.empty())
      localOps->Array.forEach(op => {
        Set.add(existingOpIds, OperationId.toString(op.id))
        localVec := SyncCausality.VersionVector.set(localVec.contents, op.deviceId, op.sequence)
      })
      switch await adapter.pullManifest() {
      | Error(err) => Error(SyncProvider.providerErrorToMessage(err))
      | Ok(remoteEnvOpt) =>
        let encryptedRemote = switch remoteEnvOpt {
        | Some(env) => Option.isSome(env.manifest.encryptionKeyId)
        | None => false
        }
        if encryptedRemote {
          // shortcut: mobile WebDAV sync omits E2EE because Hermes lacks crypto.subtle; upgrade when a native AES-GCM/PBKDF2 module is linked
          Error("Remote WebDAV vault is end-to-end encrypted. Disable encryption on that provider or wait for mobile E2EE support.")
        } else {
          let remoteBatches = switch remoteEnvOpt {
          | Some(env) => env.manifest.batches
          | None => []
          }
          let remoteVector = switch remoteEnvOpt {
          | Some(env) => env.manifest.observedVector
          | None => SyncCausality.VersionVector.empty()
          }
          let remoteRev = switch remoteEnvOpt {
          | Some(env) => env.manifest.revision
          | None => 0
          }
          let remoteEtag = switch remoteEnvOpt {
          | Some(env) => env.etag
          | None => None
          }

          // 1. Pull missing batches from remote
          let missingBatches = remoteBatches->Array.filter(b =>
            b.toSequence > SyncCausality.VersionVector.get(localVec.contents, b.deviceId)
          )
          let pulledWriteOps = []
          let pulledCount = ref(0)
          let pullErr = ref(None)
          for i in 0 to Array.length(missingBatches) - 1 {
            if Option.isNone(pullErr.contents) {
              let b = missingBatches->Array.getUnsafe(i)
              switch await adapter.pullBatch(b) {
              | Error(err) => pullErr := Some(SyncProvider.providerErrorToMessage(err))
              | Ok(blob) =>
                switch SyncProvider.decodeOperationBatch(blob) {
                | Error(err) => pullErr := Some(SyncProvider.providerErrorToMessage(err))
                | Ok(batch) =>
                  batch.operations->Array.forEach(opJson => {
                    if Option.isNone(pullErr.contents) {
                      switch SyncCodecs.decodeJournalOperation(opJson) {
                      | Error(msg) => pullErr := Some(`Remote op decode failed: ${msg}`)
                      | Ok(op) =>
                        let opKey = OperationId.toString(op.id)
                        if !Set.has(existingOpIds, opKey) {
                          Set.add(existingOpIds, opKey)
                          Array.push(pulledWriteOps, toBridgePutKeyed("operations", opKey, opJson))
                          pulledCount := pulledCount.contents + 1
                          localVec := SyncCausality.VersionVector.set(localVec.contents, op.deviceId, op.sequence)
                        }
                      }
                    }
                  })
                }
              }
            }
          }

          switch pullErr.contents {
          | Some(e) => Error(e)
          | None =>
            let persistPullRes = if Array.length(pulledWriteOps) > 0 {
              await SQLiteBridge.commitBatch(storage, ["operations"], pulledWriteOps)
            } else {
              Ok([])
            }
            switch persistPullRes {
            | Error(e) => Error(e)
            | Ok(_) =>
              // 2. Push local operations missing from remote manifest
              switch await loadAllJournalOps(storage) {
              | Error(e) => Error(e)
              | Ok(allOps) =>
                let byDevice: Map.t<string, array<journalOperation>> = Map.make()
                allOps->Array.forEach(op => {
                  if op.sequence > SyncCausality.VersionVector.get(remoteVector, op.deviceId) {
                    let k = DeviceId.toString(op.deviceId)
                    let arr = switch Map.get(byDevice, k) {
                    | Some(a) => a
                    | None =>
                      let a = []
                      Map.set(byDevice, k, a)
                      a
                    }
                    Array.push(arr, op)
                  }
                })
                let pendingGroups = []
                byDevice->Map.forEach(ops => {
                  if Array.length(ops) > 0 {
                    Array.push(pendingGroups, ((ops->Array.getUnsafe(0)).deviceId, ops))
                  }
                })

                let pushedRefs = []
                let pushedCount = ref(0)
                let pushErr = ref(None)
                for i in 0 to Array.length(pendingGroups) - 1 {
                  if Option.isNone(pushErr.contents) {
                    let (devId, ops) = pendingGroups->Array.getUnsafe(i)
                    switch SyncProvider.encodeOperationBatch(~deviceId=devId, ~ops, ~now) {
                    | Error(e) => pushErr := Some(e)
                    | Ok((batchRef, blob)) =>
                      switch await adapter.pushBatch(batchRef, blob) {
                      | Error(err) => pushErr := Some(SyncProvider.providerErrorToMessage(err))
                      | Ok(res) =>
                        Array.push(pushedRefs, res.batchRef)
                        pushedCount := pushedCount.contents + Array.length(ops)
                      }
                    }
                  }
                }

                switch pushErr.contents {
                | Some(e) => Error(e)
                | None =>
                  if Array.length(pushedRefs) > 0 {
                    let seenBatchIds = Set.make()
                    let mergedBatches = []
                    remoteBatches->Array.forEach(b => {
                      Set.add(seenBatchIds, b.batchId)
                      Array.push(mergedBatches, b)
                    })
                    pushedRefs->Array.forEach(b => {
                      if !Set.has(seenBatchIds, b.batchId) {
                        Set.add(seenBatchIds, b.batchId)
                        Array.push(mergedBatches, b)
                      }
                    })
                    let nextManifest: SyncProvider.manifest = {
                      protocolVersion: currentProtocolVersion,
                      schemaVersion: currentSyncSchemaVersion,
                      revision: remoteRev + 1,
                      updatedAt: now,
                      observedVector: SyncCausality.VersionVector.merge(remoteVector, localVec.contents),
                      batches: mergedBatches,
                      latestSnapshot: switch remoteEnvOpt {
                      | Some(env) => env.manifest.latestSnapshot
                      | None => None
                      },
                      encryptionKeyId: None,
                      unknownFields: None,
                    }
                    switch await adapter.pushManifest({
                      payload: nextManifest,
                      expectedRevision: Some(remoteRev),
                      ifMatchEtag: remoteEtag,
                    }) {
                    | Error(err) => Error(SyncProvider.providerErrorToMessage(err))
                    | Ok(_) =>
                      Ok({
                        pulledOps: pulledCount.contents,
                        pushedOps: pushedCount.contents,
                        totalOps: Array.length(allOps),
                      })
                    }
                  } else {
                    Ok({
                      pulledOps: pulledCount.contents,
                      pushedOps: 0,
                      totalOps: Array.length(allOps),
                    })
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}