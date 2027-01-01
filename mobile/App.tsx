import 'react-native-get-random-values';

/**
 * Takt/YATL — React Native Android client root component.
 *
 * M1 — Navigation shell + bottom bar + Android Back.
 *
 * Connects to the existing YATL Core via the ReScript shell
 * (`mobile/src/MobileShell.res` → `MobileShell.res.mjs`):
 *   - Init / replay workspace (Core reads)
 *   - Task create / state transition (Core writes: Commands → SQLiteBridge)
 *
 * Navigation model (per NAVIGATION.md):
 *   - Bottom bar: Calendar | Tasks | Graph | [+]  (primary views are peers)
 *   - Stack: pushed screens (Task details, Settings, …) render above the tabs,
 *     with a back arrow and no bottom bar.
 *   - Android Back order: close keyboard → close sheet/dialog → clear search or
 *     graph selection → pop pushed screen → Tasks/Graph → Calendar → exit app.
 *
 * NOTE: @react-navigation/* is the intended navigation library (it is the
 * standard RN solution and is required for proper tab/stack integration with
 * Android Back/predictive Back). It could not be `npm install`ed in this
 * environment (registry unreachable), so M1 ships a lightweight custom
 * navigator built on React Native primitives. It can be migrated to
 * react-navigation by replacing `BottomTabNavigator`/`StackNavigator` below
 * once `cd mobile && npm install @react-navigation/native …` has been run.
 * No Core modules are modified. Web UI (`src/UI/*`) is not imported.
 */

import {
  StyleSheet,
  Text,
  TextInput,
  View,
  Image,
  TouchableOpacity,
  ScrollView,
  Switch,
  Share,
  Vibration,
  BackHandler,
  Dimensions,
  Platform,
  StatusBar,
} from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import * as React from 'react';

// ReScript compiled module (mobile/src/MobileShell.res → mobile/src/MobileShell.res.mjs).
// @ts-ignore - ReScript ES module, types inferred at runtime.
import * as Core from './src/MobileShell.res.mjs';
// @ts-ignore - ReScript dynamic theme bridge for RN primitives.
import { setThemeTokens } from './src/ui/RN.res.mjs';

// M2 shared UI components (React Native primitives, strictly typed).
import {
  StateBox,
  SegmentedControl,
  EmptyState,
  Snackbar,
  BottomSheet,
  TaskRow,
  CalendarView,
  TaskListView,
  TaskDagView,
  Font,
  THEMES,
  FONT,
  getTheme,
  getThemeLogo,
  DEFAULT_THEME,
  type ThemeInfo,
  type ThemeId,
  type YatlTask,
  type ThemeTokens,
} from './src/ui';
import { SPACE, RADIUS, BORDER, TOUCH_TARGET } from './src/ui';

// M3/M4 screens (ReScript — named `make` export, no default export).
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { make as TaskListScreen } from './src/screens/TaskList.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { make as TaskGraphScreen } from './src/screens/TaskGraph.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { make as TaskDetailsScreen } from './src/screens/TaskDetails.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { make as PomodoroScreen } from './src/screens/Pomodoro.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { make as SettingsScreen } from './src/screens/Settings.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { make as PlansProjectsScreen } from './src/screens/PlansProjects.res.mjs';

import { isOk, type ReScriptOk, type ReScriptError } from './src/result';

const { width: SCREEN_WIDTH } = Dimensions.get('window');

type TabName = 'Calendar' | 'Tasks' | 'Projects' | 'Pomodoro' | 'Graph';
type StackScreen =
  | {view: 'TaskDetails'; taskId: string}
  | {view: 'Settings'}
  | {view: 'Components'};

type DateOnly = { year: number; month: number; day: number };
type Priority = 'Low' | 'Medium' | 'High';
type TimerMode = 'Countdown' | 'Stopwatch';

type FocusTimerState = {
  taskId: string;
  mode: TimerMode;
  targetMinutes: number;
  running: boolean;
  startedAtMs: number | undefined;
  accumulatedMs: number;
};

type WebDavConfig = {
  baseUrl: string;
  username: string;
  password: string;
  rootPath: string;
  autoSync: boolean;
};

const EMPTY_WEBDAV: WebDavConfig = {
  baseUrl: '',
  username: '',
  password: '',
  rootPath: '/takt',
  autoSync: false,
};

function todayDateOnly(offsetDays = 0): DateOnly {
  const dt = new Date();
  if (offsetDays !== 0) dt.setDate(dt.getDate() + offsetDays);
  return { year: dt.getFullYear(), month: dt.getMonth() + 1, day: dt.getDate() };
}

function formatDateStr(d: DateOnly): string {
  return `${String(d.year).padStart(4, '0')}-${String(d.month).padStart(2, '0')}-${String(d.day).padStart(2, '0')}`;
}

function parseDateStr(raw: string): DateOnly | undefined | 'invalid' {
  const s = raw.trim();
  if (!s) return undefined;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return 'invalid';
  const year = Number(m[1]);
  const month = Number(m[2]);
  const day = Number(m[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) return 'invalid';
  return { year, month, day };
}

type Summary = {
  taskCount: number;
  projectCount: number;
  planCount: number;
  dependencyCount: number;
  workSessionCount: number;
};

// Per-view UI state (mode, scroll, filter, zoom, selection). Each primary tab
// owns its own copy; restored across view switches. Persistence of this state
// to SQLite settings is deferred to the per-view-state milestone.
type ViewState = {
  mode: string;
  scrollY: number;
  filter: string;
  zoom: number;
  selection: string | null;
};

const EMPTY_VIEW_STATE: ViewState = {
  mode: 'Week',
  scrollY: 0,
  filter: 'All',
  zoom: 1,
  selection: null,
};

const INITIAL_VIEW_STATE: Record<TabName, ViewState> = {
  Calendar: { ...EMPTY_VIEW_STATE, mode: 'Month' },
  Tasks: { ...EMPTY_VIEW_STATE, mode: 'List' },
  Projects: { ...EMPTY_VIEW_STATE, mode: 'Projects' },
  Pomodoro: { ...EMPTY_VIEW_STATE, mode: 'Countdown' },
  Graph: { ...EMPTY_VIEW_STATE, mode: 'Layered' },
};

// Honest typing for Core storage handles (ReScript types are erased at
// compile time). `unknown` is used deliberately instead of `any`.
interface CoreHandle {
  storage: unknown;
  deviceId: unknown;
}

export default function App() {
  return (
    <SafeAreaProvider>
      <AppContent />
    </SafeAreaProvider>
  );
}

function AppContent() {
  const [state, setState] = React.useState<{
    activeTab: TabName;
    stack: StackScreen[];
    viewState: Record<TabName, ViewState>;
    summary: Summary | null;
    loading: boolean;
    error: string | null;
    theme: ThemeInfo;
    snackbar: { visible: boolean; message: string } | null;
    calendarSelectedDate: {year: number; month: number; day: number} | null;
    calendarAppState: any | null;
    tasksAppState: any | null;
    graphAppState: any | null;
    taskDetailsTaskId: string | null;
    settingsTheme: string | null;
    settingsCalendarSystem: string | null;
    settingsWeekStart: string | null;
    pomodoroMinutes: number;
    pomodoroMode: TimerMode;
    pomodoroAlert: boolean;
  }>({
    activeTab: 'Calendar',
    stack: [],
    viewState: INITIAL_VIEW_STATE,
    summary: null,
    loading: true,
    error: null,
    theme: getTheme(DEFAULT_THEME),
    snackbar: null,
    calendarSelectedDate: null,
    calendarAppState: null,
    tasksAppState: null,
    graphAppState: null,
    taskDetailsTaskId: null,
    settingsTheme: null,
    settingsCalendarSystem: null,
    settingsWeekStart: null,
    pomodoroMinutes: 25,
    pomodoroMode: 'Countdown',
    pomodoroAlert: true,
  });

  // Live Pomodoro timer lifted to AppContent so it keeps ticking across tabs
  const [focusTimer, setFocusTimer] = React.useState<FocusTimerState | undefined>(undefined);
  const completedTimerRef = React.useRef<string | null>(null);

  // Plans & Projects screen state
  const [ppSegment, setPpSegment] = React.useState<'PlansSegment' | 'ProjectsSegment'>('ProjectsSegment');
  const [ppDetail, setPpDetail] = React.useState<any>(undefined);

  // Create-task modal state
  const [createModal, setCreateModal] = React.useState<{
    visible: boolean;
    title: string;
    description: string;
    dateStr: string;
    priority: Priority;
    projectId: string | null;
    formError: string | null;
    submitting: boolean;
  }>({
    visible: false,
    title: '',
    description: '',
    dateStr: '',
    priority: 'Medium',
    projectId: null,
    formError: null,
    submitting: false,
  });

  // Settings form state (lifted so TextInput never loses focus on re-render)
  const [deviceInfo, setDeviceInfo] = React.useState<{ id: string; displayName: string }>({
    id: '',
    displayName: 'This Device',
  });
  const [deviceNameDraft, setDeviceNameDraft] = React.useState('This Device');
  const [customMinutesDraft, setCustomMinutesDraft] = React.useState('25');
  const [webdav, setWebdav] = React.useState<WebDavConfig>(EMPTY_WEBDAV);
  const [syncBusy, setSyncBusy] = React.useState(false);
  const [syncStatus, setSyncStatus] = React.useState<{ msg: string; isError: boolean } | null>(null);

  const coreRef = React.useRef<CoreHandle | null>(null);
  const [retryCount, setRetryCount] = React.useState(0);

  // --- Bootstrap: open storage, ensure device, replay workspace ----------

  React.useEffect(() => {
    let mounted = true;
    const bootstrap = async () => {
      try {
        console.log('[YATL] bootstrap: calling Core.init()');
        const initResult = await Core.init();
        console.log('[YATL] bootstrap: Core.init() returned', isOk(initResult));
        if (!isOk(initResult)) {
          setState((s) => ({ ...s, error: `Init failed: ${initResult._0}`, loading: false }));
          return;
        }
        const { storage, deviceId } = initResult._0 as CoreHandle;
        if (mounted) {
          coreRef.current = { storage, deviceId };
        }
        console.log('[YATL] bootstrap: calling Core.replayWorkspace()');
        const replayResult = await Core.replayWorkspace(storage);
        console.log('[YATL] bootstrap: Core.replayWorkspace() returned', isOk(replayResult));
        if (!isOk(replayResult)) {
          setState((s) => ({ ...s, error: `Replay failed: ${replayResult._0}`, loading: false }));
          return;
        }
        if (mounted) {
          setState((s) => ({
            ...s,
            summary: Core.workspaceSummary(replayResult._0) as Summary,
            loading: false,
            error: null,
            calendarSelectedDate: {
              year: new Date().getFullYear(),
              month: new Date().getMonth() + 1,
              day: new Date().getDate(),
            },
          }));
          // Load fonts (DESIGN-TOKENS §8)
          Font?.loadAllFonts?.();
          // Load appState for calendar view
          const coreStorage = coreRef.current!.storage;
          const today: {year: number; month: number; day: number} = {
            year: new Date().getFullYear(),
            month: new Date().getMonth() + 1,
            day: new Date().getDate(),
          };
          Core.getAppState(coreStorage, today).then((appResult: any) => {
            if (mounted && isOk(appResult)) {
              setState((s) => ({
                ...s,
                calendarAppState: appResult._0,
                tasksAppState: appResult._0,
                graphAppState: appResult._0,
              }));
            }
          });
          // Load settings from SQLite (defaulting cleanly when unset so Settings never stalls)
          Core.getThemeSetting(coreStorage).then((t: any) => {
            if (!mounted) return;
            const key = isOk(t) && t._0 ? String(t._0) : DEFAULT_THEME;
            setState((s) => ({ ...s, settingsTheme: key, theme: getTheme(key) }));
          });
          Core.getCalendarSystemSetting(coreStorage).then((c: any) => {
            if (!mounted) return;
            const val = isOk(c) && c._0 ? String(c._0) : 'Gregorian';
            setState((s) => ({ ...s, settingsCalendarSystem: val }));
          });
          Core.getWeekStartSetting(coreStorage).then((w: any) => {
            if (!mounted) return;
            const val = isOk(w) && w._0 ? String(w._0) : 'Monday';
            setState((s) => ({ ...s, settingsWeekStart: val }));
          });
          Core.getPomodoroMinutesSetting(coreStorage).then((m: any) => {
            if (!mounted) return;
            const parsed = isOk(m) && m._0 ? parseInt(String(m._0), 10) : 25;
            const mins = Number.isFinite(parsed) && parsed >= 1 && parsed <= 180 ? parsed : 25;
            setState((s) => ({ ...s, pomodoroMinutes: mins }));
            setCustomMinutesDraft(String(mins));
          });
          Core.getPomodoroModeSetting(coreStorage).then((m: any) => {
            if (!mounted) return;
            const mode: TimerMode = isOk(m) && m._0 === 'Stopwatch' ? 'Stopwatch' : 'Countdown';
            setState((s) => ({ ...s, pomodoroMode: mode }));
          });
          Core.getPomodoroAlertSetting(coreStorage).then((a: any) => {
            if (!mounted) return;
            const enabled = isOk(a) && a._0 === 'false' ? false : true;
            setState((s) => ({ ...s, pomodoroAlert: enabled }));
          });
          Core.getLocalDeviceInfo(coreStorage, deviceId).then((d: any) => {
            if (!mounted || !isOk(d)) return;
            setDeviceInfo(d._0);
            setDeviceNameDraft(d._0.displayName);
          });
          Core.getWebDavSetting(coreStorage).then((raw: any) => {
            if (!mounted || !isOk(raw) || !raw._0) return;
            try {
              const cfg = { ...EMPTY_WEBDAV, ...JSON.parse(String(raw._0)) };
              setWebdav(cfg);
              if (cfg.autoSync && cfg.baseUrl.trim()) {
                Core.syncWebDavNow(
                  coreStorage,
                  deviceId,
                  cfg.baseUrl.trim(),
                  cfg.username.trim(),
                  cfg.password,
                  cfg.rootPath.trim() || '/takt',
                  Date.now(),
                ).then((res: any) => {
                  if (!mounted) return;
                  if (isOk(res)) {
                    const r = res._0;
                    setSyncStatus({
                      msg: `Auto-synced (pulled ${r.pulledOps}, pushed ${r.pushedOps})`,
                      isError: false,
                    });
                    if (r.pulledOps > 0) {
                      Core.getAppState(coreStorage, today).then((appRes: any) => {
                        if (mounted && isOk(appRes)) {
                          setState((s) => ({
                            ...s,
                            calendarAppState: appRes._0,
                            tasksAppState: appRes._0,
                            graphAppState: appRes._0,
                          }));
                        }
                      });
                    }
                  } else {
                    setSyncStatus({ msg: `Auto-sync failed: ${res._0}`, isError: true });
                  }
                });
              }
            } catch (_e) {}
          });
        }
      } catch (e) {
        console.error('YATL bootstrap error:', e);
        if (mounted) {
          const msg = e instanceof Error ? e.message : String(e);
          const stack = e instanceof Error && e.stack ? `\n${e.stack.split('\n').slice(0, 6).join('\n')}` : '';
          setState((s) => ({
            ...s,
            error: `${msg}${stack}`,
            loading: false,
          }));
        }
      }
    };
    bootstrap();
    return () => { mounted = false; };
  }, [retryCount]);

  // Countdown completion alert (vibrate + snackbar once per focus session)
  React.useEffect(() => {
    if (!focusTimer || !focusTimer.running || focusTimer.mode !== 'Countdown') return;
    const sessionKey = `${focusTimer.taskId}:${focusTimer.targetMinutes}:${focusTimer.startedAtMs ?? 0}`;
    const id = setInterval(() => {
      const live = focusTimer.startedAtMs ? Math.max(0, Date.now() - focusTimer.startedAtMs) : 0;
      const elapsedSec = Math.floor((focusTimer.accumulatedMs + live) / 1000);
      if (elapsedSec >= focusTimer.targetMinutes * 60 && completedTimerRef.current !== sessionKey) {
        completedTimerRef.current = sessionKey;
        if (state.pomodoroAlert) {
          try { Vibration.vibrate([0, 260, 120, 260]); } catch (_e) {}
        }
        setState((s) => ({
          ...s,
          snackbar: { visible: true, message: `Focus session complete (${focusTimer.targetMinutes}m)` },
        }));
      }
    }, 1000);
    return () => clearInterval(id);
  }, [focusTimer, state.pomodoroAlert]);

  const summary = state.summary;

  // --- Core writes ---------------------------------------------------------

  const openCreateTaskModal = (opts?: { date?: DateOnly | null; projectId?: string | null }) => {
    const initialDate = opts && 'date' in opts
      ? (opts.date ? formatDateStr(opts.date) : '')
      : (state.activeTab === 'Calendar' && state.calendarSelectedDate
        ? formatDateStr(state.calendarSelectedDate)
        : '');
    setCreateModal({
      visible: true,
      title: '',
      description: '',
      dateStr: initialDate,
      priority: 'Medium',
      projectId: opts?.projectId ?? null,
      formError: null,
      submitting: false,
    });
  };

  const submitCreateTaskModal = async () => {
    const ref = coreRef.current;
    if (!ref) return;
    const cleanTitle = createModal.title.trim();
    if (!cleanTitle) {
      setCreateModal((m) => ({ ...m, formError: 'Please enter a task title.' }));
      return;
    }
    const parsedDate = parseDateStr(createModal.dateStr);
    if (parsedDate === 'invalid') {
      setCreateModal((m) => ({ ...m, formError: 'Date must be YYYY-MM-DD (or leave blank).' }));
      return;
    }
    setCreateModal((m) => ({ ...m, submitting: true, formError: null }));
    const { storage, deviceId } = ref;
    const result = await Core.createTask(
      storage,
      deviceId,
      cleanTitle,
      createModal.description.trim(),
      createModal.priority,
      createModal.projectId ?? undefined,
      parsedDate,
      Date.now(),
    );
    if (!isOk(result)) {
      setCreateModal((m) => ({ ...m, submitting: false, formError: String(result._0) }));
      return;
    }
    setCreateModal((m) => ({ ...m, visible: false, submitting: false }));
    await refreshSummary();
    await refreshCalendarAppState();
    setState((s) => ({
      ...s,
      snackbar: { visible: true, message: 'Task created' },
    }));
  };

  const createSampleTask = () => openCreateTaskModal();

  const toggleFirstTaskStatus = async () => {
    const ref = coreRef.current;
    if (!ref) {
      setState((s) => ({ ...s, error: 'Core storage not ready yet.' }));
      return;
    }
    const { storage, deviceId } = ref;
    const replayResult = await Core.replayWorkspace(storage);
    if (!isOk(replayResult)) {
      setState((s) => ({ ...s, error: `Replay failed: ${replayResult._0}` }));
      return;
    }
    const tasks = (replayResult._0 as { liveTasks?: unknown[] }).liveTasks || [];
    if (tasks.length === 0) {
      setState((s) => ({ ...s, error: 'No tasks to transition.' }));
      return;
    }
    const task = tasks[0] as { id: string; status: string };
    const nextStatus = task.status === 'Done' ? 'Todo' : 'Done';
    const result = await Core.transitionTaskStatus(
      storage,
      deviceId,
      task.id,
      nextStatus,
      Date.now(),
    );
    if (!isOk(result)) {
      setState((s) => ({ ...s, error: `Transition failed: ${result._0}` }));
      return;
    }
    await refreshSummary();
    setState((s) => ({
      ...s,
      snackbar: {
        visible: true,
        message: `Task ${nextStatus}`,
      },
    }));
  };

  const refreshSummary = async () => {
    const ref = coreRef.current;
    if (!ref) return;
    const { storage } = ref;
    const replayResult = await Core.replayWorkspace(storage);
    if (isOk(replayResult)) {
      setState((s) => ({ ...s, summary: Core.workspaceSummary(replayResult._0) as Summary }));
    }
  };

  // --- Calendar view handlers ----------------------------------------------

  const onSelectCalendarDate = (d: {year: number; month: number; day: number}) =>
    setState((s) => ({ ...s, calendarSelectedDate: d }));

  const onAdvanceCalendarTask = async (task: any) => {
    const ref = coreRef.current;
    if (!ref) return;
    const { storage, deviceId } = ref;
    const next = task.status === "Done" ? "Todo" : "Done";
    const result = await Core.transitionTaskStatus(
      storage,
      deviceId,
      task.id,
      next,
      Date.now(),
    );
    if (!isOk(result)) {
      setState((s) => ({ ...s, error: `Transition failed: ${result._0}` }));
      return;
    }
    await refreshCalendarAppState();
    setState((s) => ({
      ...s,
      snackbar: { visible: true, message: `Task ${next}` },
    }));
  };

  const onCreateCalendarTask = (d: DateOnly) => {
    openCreateTaskModal({ date: d });
  };

  const refreshCalendarAppState = async () => {
    const ref = coreRef.current;
    if (!ref) return;
    const { storage } = ref;
    const today = state.calendarSelectedDate ?? {
      year: new Date().getFullYear(),
      month: new Date().getMonth() + 1,
      day: new Date().getDate(),
    };
    const calResult = await Core.getAppState(storage, today);
    if (isOk(calResult)) {
      setState((s) => ({
        ...s,
        calendarAppState: calResult._0,
        tasksAppState: calResult._0,
        graphAppState: calResult._0,
      }));
    }
  };

  // --- Navigation actions --------------------------------------------------

  const pushScreen = (screen: StackScreen) =>
    setState((s) => ({
      ...s,
      stack: [...s.stack, screen],
      taskDetailsTaskId:
        screen.view === 'TaskDetails' ? screen.taskId : s.taskDetailsTaskId,
    }));

  const popScreen = () =>
    setState((s) => {
      const popped = s.stack.length > 0 ? s.stack[s.stack.length - 1] : null;
      const nextStack = s.stack.length > 0 ? s.stack.slice(0, -1) : s.stack;
      let nextTaskId = s.taskDetailsTaskId;
      if (popped?.view === 'TaskDetails' && s.taskDetailsTaskId === popped.taskId) {
        nextTaskId = null;
      }
      return { ...s, stack: nextStack, taskDetailsTaskId: nextTaskId };
    });

  const setTab = (tab: TabName) =>
    setState((s) => ({ ...s, activeTab: tab, stack: [] }));

  // --- Android Back handler (per NAVIGATION.md order) ---------------------

  React.useEffect(() => {
    const handleBack = (): boolean => {
      if (createModal.visible) {
        setCreateModal((m) => ({ ...m, visible: false }));
        return true;
      }
      const { stack, activeTab } = state;
      // Pop pushed screen.
      if (stack.length > 0) {
        popScreen();
        return true;
      }
      // From other tabs, return to Calendar.
      if (activeTab !== 'Calendar') {
        setTab('Calendar');
        return true;
      }
      // From Calendar, exit the app.
      BackHandler.exitApp();
      return true;
    };
    const subscription = BackHandler.addEventListener('hardwareBackPress', handleBack);
    return () => subscription.remove();
  }, [createModal.visible, state.stack, state.activeTab]);

  // --- Render --------------------------------------------------------------

  const t = state.theme.tokens;
  setThemeTokens(t);
  const statusBarStyle = state.theme.isDark ? 'light-content' : 'dark-content';

  if (state.loading) {
    return (
      <SafeAreaView style={[styles.container, { backgroundColor: t.bg }]}>
        <StatusBar barStyle={statusBarStyle} />
        <View style={styles.center}>
          <Image
            source={getThemeLogo(state.theme.id)}
            style={[styles.splashLogo, { borderColor: t.border }]}
            accessibilityLabel="YATL"
          />
          <Text style={[styles.text, { color: t.textMuted, marginTop: SPACE.md }]}>
            Loading workspace…
          </Text>
        </View>
      </SafeAreaView>
    );
  }

  if (state.error) {
    return (
      <SafeAreaView style={[styles.container, { backgroundColor: t.bg }]}>
        <StatusBar barStyle={statusBarStyle} />
        <View style={styles.center}>
          <Text style={[styles.error, { color: t.danger }]}>Error: {state.error}</Text>
          <TouchableOpacity
            style={[styles.retryBtn, { backgroundColor: t.surface, borderColor: t.border }]}
            onPress={() => {
              setState((s) => ({ ...s, loading: true, error: null }));
              setRetryCount((c) => c + 1);
            }}
          >
            <Text style={[styles.retryText, { color: t.accent }]}>Retry</Text>
          </TouchableOpacity>
        </View>
      </SafeAreaView>
    );
  }

  // When a stack screen is pushed, render it full-screen (no bottom bar).
  if (state.stack.length > 0) {
    const screen = state.stack[state.stack.length - 1];
    return (
      <SafeAreaView style={[styles.container, { backgroundColor: t.bg }]}>
        <StatusBar barStyle={statusBarStyle} />
        <View style={[styles.stackScreen, { backgroundColor: t.bg }]}>
          <View
            style={[
              styles.stackHeader,
              { backgroundColor: t.surface, borderBottomColor: t.separator },
            ]}
          >
            <TouchableOpacity
              style={[styles.iconPillBtn, { backgroundColor: t.bg, borderColor: t.separator }]}
              onPress={popScreen}
              activeOpacity={0.7}
              accessibilityLabel="Back"
            >
              <Text style={[styles.backText, { color: t.accent }]}>‹</Text>
            </TouchableOpacity>
            <Text style={[styles.stackTitle, { color: t.text }]}>
              {screen.view === 'TaskDetails'
                ? 'Task details'
                : screen.view === 'Settings'
                  ? 'Settings'
                  : 'Components'}
            </Text>
          </View>
          <ScrollView
            style={[styles.scroll, { backgroundColor: t.bg }]}
            contentContainerStyle={styles.scrollContent}
            keyboardShouldPersistTaps="handled"
          >
            <View
              key={state.theme.id}
              style={[
                styles.card,
                { backgroundColor: t.surface, borderColor: t.separator },
              ]}
            >
              {screen.view === 'Components' ? (
                <ComponentsDemo theme={state.theme} onThemeChange={(next) => setState((s) => ({ ...s, theme: next }))} />
              ) : screen.view === 'TaskDetails' ? (
                renderTaskDetailsTab()
              ) : (
                renderSettingsTab()
              )}
              {screen.view === 'TaskDetails' && state.taskDetailsTaskId && (
                <TouchableOpacity style={[styles.btn, { backgroundColor: t.accent }]} onPress={popScreen}>
                  <Text style={[styles.btnText, { color: t.onAccent }]}>Back</Text>
                </TouchableOpacity>
              )}
            </View>
          </ScrollView>
        </View>
      </SafeAreaView>
    );
  }

  // Bottom-tab root (Calendar | Tasks | Projects | Pomodoro | Graph).
  const activeProjects = (state.calendarAppState?.projects || []).filter((p: any) => !p.archived);

  return (
    <SafeAreaView style={[styles.container, { backgroundColor: t.bg }]}>
      <StatusBar barStyle={statusBarStyle} />

      {/* Top bar: colorful theme mascot logo | active view title | + task & settings */}
      <View
        style={[
          styles.topBar,
          { backgroundColor: t.surface, borderBottomColor: t.separator },
        ]}
      >
        <TouchableOpacity
          style={styles.logoBtn}
          onPress={() => setTab('Calendar')}
          activeOpacity={0.75}
          accessibilityLabel="YATL home"
        >
          <Image
            source={getThemeLogo(state.theme.id)}
            style={[styles.logoImage, { borderColor: t.border }]}
          />
        </TouchableOpacity>
        <Text style={[styles.tabTitle, { color: t.text }]}>{state.activeTab}</Text>
        <View style={styles.topBarActions}>
          <TouchableOpacity
            style={[styles.topAddBtn, { backgroundColor: t.accent }]}
            onPress={() => openCreateTaskModal()}
            activeOpacity={0.85}
            accessibilityLabel="Add task"
          >
            <Text style={[styles.topAddText, { color: t.onAccent }]}>+</Text>
          </TouchableOpacity>
          <TouchableOpacity
            style={[styles.iconPillBtn, { backgroundColor: t.bg, borderColor: t.separator }]}
            onPress={() => pushScreen({view: 'Settings'})}
            activeOpacity={0.7}
            accessibilityLabel="Settings"
          >
            <Text style={[styles.menuText, { color: t.text }]}>⚙</Text>
          </TouchableOpacity>
        </View>
      </View>

      {/* Tab content */}
      <View key={state.theme.id} style={[styles.tabContent, { backgroundColor: t.bg }]}>
        {state.activeTab === 'Calendar' && renderCalendarTab()}
        {state.activeTab === 'Tasks' && renderTasksTab()}
        {state.activeTab === 'Projects' && renderPlansProjectsTab()}
        {state.activeTab === 'Pomodoro' && renderPomodoroTab()}
        {state.activeTab === 'Graph' && renderGraphTab()}
      </View>

      {/* Floating Snackbar */}
      {state.snackbar && (
        <Snackbar
          visible={state.snackbar.visible}
          message={state.snackbar.message}
          duration={4000}
          onDismiss={() => setState((s) => ({ ...s, snackbar: null }))}
          theme={t}
        />
      )}

      {/* New Task BottomSheet */}
      <BottomSheet
        visible={createModal.visible}
        onClose={() => setCreateModal((m) => ({ ...m, visible: false }))}
        theme={t}
      >
        <ScrollView keyboardShouldPersistTaps="handled" style={{ maxHeight: 460 }}>
          <View style={{ gap: SPACE.md, paddingBottom: SPACE.md }}>
            <Text style={[styles.sectionTitle, { color: t.text }]}>New task</Text>

            <View style={{ gap: 6 }}>
              <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Title</Text>
              <TextInput
                style={[
                  styles.input,
                  { color: t.text, backgroundColor: t.bg, borderColor: t.border },
                ]}
                placeholder="What needs to be done?"
                placeholderTextColor={t.textMuted}
                value={createModal.title}
                onChangeText={(v) => setCreateModal((m) => ({ ...m, title: v, formError: null }))}
                autoFocus={true}
                returnKeyType="done"
                onSubmitEditing={submitCreateTaskModal}
              />
            </View>

            <View style={{ gap: 6 }}>
              <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Notes (optional)</Text>
              <TextInput
                style={[
                  styles.input,
                  { color: t.text, backgroundColor: t.bg, borderColor: t.border, minHeight: 56 },
                ]}
                placeholder="Details…"
                placeholderTextColor={t.textMuted}
                value={createModal.description}
                onChangeText={(v) => setCreateModal((m) => ({ ...m, description: v }))}
                multiline={true}
              />
            </View>

            <View style={{ gap: 6 }}>
              <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Scheduled date</Text>
              <View style={styles.chipRow}>
                {[
                  { label: 'Today', val: formatDateStr(todayDateOnly(0)) },
                  { label: 'Tomorrow', val: formatDateStr(todayDateOnly(1)) },
                  { label: 'No date', val: '' },
                ].map((opt) => {
                  const active = createModal.dateStr === opt.val;
                  return (
                    <TouchableOpacity
                      key={opt.label}
                      style={[
                        styles.chip,
                        {
                          backgroundColor: active ? t.selected : t.bg,
                          borderColor: active ? t.accent : t.border,
                        },
                      ]}
                      onPress={() => setCreateModal((m) => ({ ...m, dateStr: opt.val, formError: null }))}
                    >
                      <Text style={[styles.chipText, { color: active ? t.accent : t.text }]}>
                        {opt.label}
                      </Text>
                    </TouchableOpacity>
                  );
                })}
              </View>
              <TextInput
                style={[
                  styles.input,
                  { color: t.text, backgroundColor: t.bg, borderColor: t.border },
                ]}
                placeholder="YYYY-MM-DD (optional)"
                placeholderTextColor={t.textMuted}
                value={createModal.dateStr}
                onChangeText={(v) => setCreateModal((m) => ({ ...m, dateStr: v, formError: null }))}
              />
            </View>

            <View style={{ gap: 6 }}>
              <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Priority</Text>
              <SegmentedControl
                items={[
                  { label: 'Low', value: 'Low' },
                  { label: 'Medium', value: 'Medium' },
                  { label: 'High', value: 'High' },
                ]}
                value={createModal.priority}
                onChange={(v) => setCreateModal((m) => ({ ...m, priority: v as Priority }))}
                theme={t}
              />
            </View>

            {activeProjects.length > 0 && (
              <View style={{ gap: 6 }}>
                <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Project</Text>
                <View style={styles.chipRow}>
                  <TouchableOpacity
                    style={[
                      styles.chip,
                      {
                        backgroundColor: createModal.projectId === null ? t.selected : t.bg,
                        borderColor: createModal.projectId === null ? t.accent : t.border,
                      },
                    ]}
                    onPress={() => setCreateModal((m) => ({ ...m, projectId: null }))}
                  >
                    <Text
                      style={[
                        styles.chipText,
                        { color: createModal.projectId === null ? t.accent : t.text },
                      ]}
                    >
                      None
                    </Text>
                  </TouchableOpacity>
                  {activeProjects.map((proj: any) => {
                    const active = createModal.projectId === proj.id;
                    return (
                      <TouchableOpacity
                        key={proj.id}
                        style={[
                          styles.chip,
                          {
                            backgroundColor: active ? t.selected : t.bg,
                            borderColor: active ? t.accent : t.border,
                          },
                        ]}
                        onPress={() => setCreateModal((m) => ({ ...m, projectId: proj.id }))}
                      >
                        <Text style={[styles.chipText, { color: active ? t.accent : t.text }]}>
                          {proj.name}
                        </Text>
                      </TouchableOpacity>
                    );
                  })}
                </View>
              </View>
            )}

            {createModal.formError && (
              <Text style={[styles.inlineError, { color: t.danger }]}>{createModal.formError}</Text>
            )}

            <View style={styles.modalActions}>
              <TouchableOpacity
                style={[styles.outlinePillBtn, { borderColor: t.border, backgroundColor: t.bg }]}
                onPress={() => setCreateModal((m) => ({ ...m, visible: false }))}
              >
                <Text style={[styles.outlinePillText, { color: t.textMuted }]}>Cancel</Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={[
                  styles.btn,
                  {
                    backgroundColor: t.accent,
                    marginVertical: 0,
                    opacity: createModal.submitting ? 0.6 : 1,
                  },
                ]}
                disabled={createModal.submitting}
                onPress={submitCreateTaskModal}
              >
                <Text style={[styles.btnText, { color: t.onAccent }]}>
                  {createModal.submitting ? 'Saving…' : 'Create task'}
                </Text>
              </TouchableOpacity>
            </View>
          </View>
        </ScrollView>
      </BottomSheet>

      {/* Bottom bar: 5 main tabs */}
      <View
        style={[
          styles.bottomBar,
          { backgroundColor: t.surface, borderTopColor: t.separator },
        ]}
      >
        <BottomTab
          name="Calendar"
          active={state.activeTab === 'Calendar'}
          onPress={() => setTab('Calendar')}
          theme={t}
        />
        <BottomTab
          name="Tasks"
          active={state.activeTab === 'Tasks'}
          onPress={() => setTab('Tasks')}
          theme={t}
        />
        <BottomTab
          name="Projects"
          active={state.activeTab === 'Projects'}
          onPress={() => setTab('Projects')}
          theme={t}
        />
        <BottomTab
          name="Pomodoro"
          label="Focus"
          active={state.activeTab === 'Pomodoro'}
          badge={Boolean(focusTimer?.running)}
          onPress={() => setTab('Pomodoro')}
          theme={t}
        />
        <BottomTab
          name="Graph"
          active={state.activeTab === 'Graph'}
          onPress={() => setTab('Graph')}
          theme={t}
        />
      </View>
    </SafeAreaView>
  );

  // ---- Tab views ----------------------------------------------------------

  function renderCalendarTab() {
    const { calendarSelectedDate, calendarAppState } = state;
    if (!calendarSelectedDate || !calendarAppState) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Loading calendar…</Text>
          </View>
        </ScrollView>
      );
    }

    // Compute derivationsMap from appState tasks + dependencies
    const derivationsMap = new Map<string, any>();
    calendarAppState.tasks.forEach((t2: any) => {
      const blocking = calendarAppState.dependencies.filter((d: any) => d.successorId === t2.id);
      const isBlocked = blocking.some((d: any) => {
        const pred = calendarAppState.tasks.find((t3: any) => t3.id === d.predecessorId);
        return pred && pred.status !== "Done";
      });
      derivationsMap.set(t2.id, {
        taskId: t2.id,
        isBlocked,
        isOverdue: false,
        overdueDays: 0,
        earliestEligibleDate: undefined,
        conflicts: [],
      });
    });

    // Compute projectById map from appState projects
    const projectById = new Map<string, any>();
    calendarAppState.projects.forEach((p: any) => {
      projectById.set(p.id, p);
    });

    const onOpenCalendarTask = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onOpenRowMenu = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const calMode = state.viewState.Calendar.mode;
    const resMode =
      calMode === 'Day' ? 'DayMode' : calMode === 'Week' ? 'WeekMode' : 'MonthMode';
    const setCalMode = (nextMode: string) =>
      setState((s) => ({
        ...s,
        viewState: {
          ...s.viewState,
          Calendar: { ...s.viewState.Calendar, mode: nextMode },
        },
      }));

    return (
      <View style={{ flex: 1, backgroundColor: t.bg }}>
        <View
          style={[
            styles.calModeBar,
            { backgroundColor: t.surface, borderBottomColor: t.separator },
          ]}
        >
          <SegmentedControl
            items={[
              { label: 'Day', value: 'Day' },
              { label: 'Week', value: 'Week' },
              { label: 'Month', value: 'Month' },
            ]}
            value={calMode}
            onChange={setCalMode}
            theme={t}
          />
        </View>
        <CalendarView
          appState={calendarAppState}
          derivationsMap={derivationsMap}
          projectById={projectById}
          calendarSystem={(state.settingsCalendarSystem as any) || "Gregorian"}
          weekStart={(state.settingsWeekStart as any) || "Monday"}
          mode={resMode}
          selectedDate={calendarSelectedDate}
          onSelectDate={onSelectCalendarDate}
          onOpenDayFromMonth={(d: DateOnly) => {
            onSelectCalendarDate(d);
            setCalMode('Day');
          }}
          onAdvanceState={onAdvanceCalendarTask}
          onOpenTask={onOpenCalendarTask}
          onOpenRowMenu={onOpenRowMenu}
          onCreateOnDate={onCreateCalendarTask}
        />
      </View>
    );
  }

  function renderTasksTab() {
    const { tasksAppState } = state;
    if (!tasksAppState) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Loading tasks…</Text>
          </View>
        </ScrollView>
      );
    }

    // Compute projectById map from appState projects
    const projectById = new Map<string, any>();
    tasksAppState.projects.forEach((p: any) => {
      projectById.set(p.id, p);
    });

    const onAdvanceTasksTask = async (task: any) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      const next = task.status === "Done" ? "Todo" : "Done";
      const result = await Core.transitionTaskStatus(
        storage,
        deviceId,
        task.id,
        next,
        Date.now(),
      );
      if (!isOk(result)) {
        setState((s) => ({ ...s, error: `Transition failed: ${result._0}` }));
        return;
      }
      await refreshCalendarAppState();
      setState((s) => ({
        ...s,
        snackbar: { visible: true, message: `Task ${next}` },
      }));
    };

    const onOpenTasksTask = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onOpenTasksRowMenu = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onOpenTasksCreate = () => {
      openCreateTaskModal();
    };

    return (
      <TaskListScreen
        appState={tasksAppState}
        projectById={projectById}
        calendarSystem={(state.settingsCalendarSystem as any) || "Gregorian"}
        onAdvanceState={onAdvanceTasksTask}
        onOpenTask={onOpenTasksTask}
        onOpenRowMenu={onOpenTasksRowMenu}
        onOpenCreate={onOpenTasksCreate}
      />
    );
  }

  function renderGraphTab() {
    const { graphAppState } = state;
    if (!graphAppState) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Loading graph…</Text>
          </View>
        </ScrollView>
      );
    }

    // Compute projectById map from appState projects
    const projectById = new Map<string, any>();
    graphAppState.projects.forEach((p: any) => {
      projectById.set(p.id, p);
    });

    const onAdvanceGraphTask = async (task: any) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      const next = task.status === "Done" ? "Todo" : "Done";
      const result = await Core.transitionTaskStatus(
        storage,
        deviceId,
        task.id,
        next,
        Date.now(),
      );
      if (!isOk(result)) {
        setState((s) => ({ ...s, error: `Transition failed: ${result._0}` }));
        return;
      }
      await refreshCalendarAppState();
      setState((s) => ({
        ...s,
        snackbar: { visible: true, message: `Task ${next}` },
      }));
    };

    const onOpenGraphTask = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onOpenGraphRowMenu = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onAddGraphDependency = (
      predecessorId: string,
      successorId: string,
      lagDays: number,
    ) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.addDependency(
        storage,
        deviceId,
        predecessorId,
        successorId,
        lagDays,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, snackbar: { visible: true, message: `Dependency error: ${result._0}` } }));
          return;
        }
        refreshCalendarAppState();
        setState((s) => ({ ...s, snackbar: { visible: true, message: 'Dependency added' } }));
      });
    };

    const onGoToGraphTasks = () => {
      setTab('Tasks');
    };

    return (
      <TaskGraphScreen
        appState={graphAppState}
        projectById={projectById}
        onAdvanceState={onAdvanceGraphTask}
        onOpenTask={onOpenGraphTask}
        onOpenRowMenu={onOpenGraphRowMenu}
        onAddDependency={onAddGraphDependency}
        onGoToTasks={onGoToGraphTasks}
      />
    );
  }

  function renderTaskDetailsTab() {
    const { taskDetailsTaskId, graphAppState, tasksAppState } = state;
    if (!taskDetailsTaskId || (!graphAppState && !tasksAppState)) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Loading task details…</Text>
          </View>
        </ScrollView>
      );
    }

    // Find the task from either graph or tasks appState
    const appState = graphAppState ?? tasksAppState;
    const task = appState.tasks.find((item: any) => item.id === taskDetailsTaskId);
    if (!task) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Task not found.</Text>
          </View>
        </ScrollView>
      );
    }

    // Compute projectById map from appState projects
    const projectById = new Map<string, any>();
    appState.projects.forEach((p: any) => {
      projectById.set(p.id, p);
    });

    const onUpdateTaskTitle = (title: string) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.updateTask(
        storage,
        deviceId,
        task.id,
        title,
        undefined,
        undefined,
        undefined,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Update failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
      });
    };

    const onUpdateTaskDescription = (desc: string) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.updateTask(
        storage,
        deviceId,
        task.id,
        undefined,
        desc,
        undefined,
        undefined,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Update failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
      });
    };

    const onChangeTaskState = (nextStatus: 'Todo' | 'Done' | 'InProgress' | 'Inbox' | 'Cancelled') => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.transitionTaskStatus(
        storage,
        deviceId,
        task.id,
        nextStatus,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Transition failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
        setState((s) => ({
          ...s,
          snackbar: { visible: true, message: `Task ${nextStatus}` },
        }));
      });
    };

    const onRescheduleTask = (date: {year: number; month: number; day: number} | null | undefined) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.updateTask(
        storage,
        deviceId,
        task.id,
        undefined,
        undefined,
        undefined,
        date ?? null,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Reschedule failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
      });
    };

    const onChangeTaskProject = (projectId: string | null | undefined) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.updateTask(
        storage,
        deviceId,
        task.id,
        undefined,
        undefined,
        projectId ?? null,
        undefined,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Project change failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
      });
    };

    const onAddTaskDependency = (predecessorId: string, successorId: string, lagDays: number) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.addDependency(
        storage,
        deviceId,
        predecessorId,
        successorId,
        lagDays,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Add dependency failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
      });
    };

    const onRemoveTaskDependency = (dependencyId: string) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      Core.removeDependency(
        storage,
        deviceId,
        dependencyId,
        Date.now(),
      ).then((result: any) => {
        if (!isOk(result)) {
          setState((s) => ({ ...s, error: `Remove dependency failed: ${result._0}` }));
          return;
        }
        refreshCalendarAppState();
      });
    };

    const onOpenTaskFromDetails = (nextTask: any) => {
      pushScreen({ view: 'TaskDetails', taskId: nextTask.id });
    };

    const onStartPomodoroFromDetails = (focusTask: any) => {
      completedTimerRef.current = null;
      setFocusTimer({
        taskId: focusTask.id,
        mode: state.pomodoroMode,
        targetMinutes: state.pomodoroMinutes,
        running: true,
        startedAtMs: Date.now(),
        accumulatedMs: 0,
      });
      setTab('Pomodoro');
    };

    return (
      <TaskDetailsScreen
        task={task}
        appState={appState}
        projectById={projectById}
        calendarSystem={(state.settingsCalendarSystem as any) || "Gregorian"}
        onUpdateTitle={onUpdateTaskTitle}
        onUpdateDescription={onUpdateTaskDescription}
        onChangeState={onChangeTaskState}
        onReschedule={onRescheduleTask}
        onChangeProject={onChangeTaskProject}
        onAddDependency={onAddTaskDependency}
        onRemoveDependency={onRemoveTaskDependency}
        onOpenTask={onOpenTaskFromDetails}
        onStartPomodoro={onStartPomodoroFromDetails}
      />
    );
  }

  // ---- Settings tab -------------------------------------------------------

  function renderSettingsTab() {
    const ref = coreRef.current;
    if (!ref) {
      return (
        <View style={styles.center}>
          <Text style={[styles.text, { color: t.textMuted }]}>Core storage not ready.</Text>
        </View>
      );
    }
    const { storage, deviceId } = ref;

    const calendarSys = state.settingsCalendarSystem === 'Jalali' ? 'Jalali' : 'Gregorian';
    const weekStartDay =
      state.settingsWeekStart === 'Saturday'
        ? 'Saturday'
        : state.settingsWeekStart === 'Sunday'
        ? 'Sunday'
        : 'Monday';

    const onSettingsThemeChange = (themeKey: ThemeId) => {
      const next = getTheme(themeKey);
      setThemeTokens(next.tokens);
      setState((s) => ({ ...s, settingsTheme: next.id, theme: next }));
      Core.setThemeSetting(storage, next.id);
    };

    const onSettingsCalendarSystemChange = (cs: string) => {
      const key = cs === 'Jalali' ? 'Jalali' : 'Gregorian';
      setState((s) => ({ ...s, settingsCalendarSystem: key }));
      Core.setCalendarSystemSetting(storage, key);
    };

    const onSettingsWeekStartChange = (ws: string) => {
      const key = ws === 'Saturday' ? 'Saturday' : ws === 'Sunday' ? 'Sunday' : 'Monday';
      setState((s) => ({ ...s, settingsWeekStart: key }));
      Core.setWeekStartSetting(storage, key);
    };

    const onPomodoroMinutesChange = (mins: number) => {
      const clamped = Math.max(1, Math.min(180, Math.round(mins)));
      setState((s) => ({ ...s, pomodoroMinutes: clamped }));
      setCustomMinutesDraft(String(clamped));
      Core.setPomodoroMinutesSetting(storage, String(clamped));
    };

    const onPomodoroModeChange = (mode: string) => {
      const next: TimerMode = mode === 'Stopwatch' ? 'Stopwatch' : 'Countdown';
      setState((s) => ({ ...s, pomodoroMode: next }));
      Core.setPomodoroModeSetting(storage, next);
    };

    const onPomodoroAlertChange = (enabled: boolean) => {
      setState((s) => ({ ...s, pomodoroAlert: enabled }));
      Core.setPomodoroAlertSetting(storage, enabled ? 'true' : 'false');
    };

    const onSaveDeviceName = async () => {
      const res = await Core.renameLocalDevice(storage, deviceId, deviceNameDraft, Date.now());
      if (!isOk(res)) {
        setSyncStatus({ msg: String(res._0), isError: true });
        return;
      }
      setDeviceInfo((d) => ({ ...d, displayName: deviceNameDraft.trim() }));
      setState((s) => ({ ...s, snackbar: { visible: true, message: 'Device name updated' } }));
    };

    const saveWebDavSettings = async (cfg: WebDavConfig) => {
      setWebdav(cfg);
      await Core.setWebDavSetting(storage, JSON.stringify(cfg));
    };

    const onTestWebDav = async () => {
      if (!webdav.baseUrl.trim()) {
        setSyncStatus({ msg: 'Enter a WebDAV HTTPS URL first.', isError: true });
        return;
      }
      setSyncBusy(true);
      setSyncStatus(null);
      await saveWebDavSettings(webdav);
      const res = await Core.testWebDavConnection(
        webdav.baseUrl.trim(),
        webdav.username.trim(),
        webdav.password,
        webdav.rootPath.trim() || '/takt',
      );
      setSyncBusy(false);
      if (isOk(res)) {
        setSyncStatus({ msg: 'WebDAV connection succeeded.', isError: false });
      } else {
        setSyncStatus({ msg: String(res._0), isError: true });
      }
    };

    const onSyncNow = async () => {
      if (!webdav.baseUrl.trim()) {
        setSyncStatus({ msg: 'Enter a WebDAV HTTPS URL first.', isError: true });
        return;
      }
      setSyncBusy(true);
      setSyncStatus(null);
      await saveWebDavSettings(webdav);
      const res = await Core.syncWebDavNow(
        storage,
        deviceId,
        webdav.baseUrl.trim(),
        webdav.username.trim(),
        webdav.password,
        webdav.rootPath.trim() || '/takt',
        Date.now(),
      );
      setSyncBusy(false);
      if (isOk(res)) {
        const r = res._0;
        setSyncStatus({
          msg: `Synced cleanly — pulled ${r.pulledOps}, pushed ${r.pushedOps} ops (${r.totalOps} total).`,
          isError: false,
        });
        await refreshSummary();
        await refreshCalendarAppState();
      } else {
        setSyncStatus({ msg: String(res._0), isError: true });
      }
    };

    const onExportBackup = async () => {
      const res = await Core.exportWorkspaceJson(storage, todayDateOnly(0));
      if (!isOk(res)) {
        setSyncStatus({ msg: `Export failed: ${res._0}`, isError: true });
        return;
      }
      try {
        await Share.share({ message: String(res._0), title: 'YATL workspace backup JSON' });
      } catch (_e) {}
    };

    return (
      <View style={{ gap: SPACE.xl }}>
        {/* Theme */}
        <View>
          <Text style={[styles.sectionTitle, { color: t.text }]}>Theme</Text>
          <Text style={[styles.muted, { color: t.textMuted }]}>
            Persian Landscapes — eight light and dark palettes
          </Text>
          <View style={styles.themeGrid}>
            {THEMES.map((item) => {
              const active = state.theme.id === item.id;
              return (
                <TouchableOpacity
                  key={item.id}
                  style={[
                    styles.themeCard,
                    {
                      backgroundColor: item.tokens.bg,
                      borderColor: active ? item.tokens.accent : t.separator,
                      borderWidth: active ? 2 : 1,
                    },
                  ]}
                  onPress={() => onSettingsThemeChange(item.id)}
                  activeOpacity={0.75}
                >
                  <Image
                    source={getThemeLogo(item.id)}
                    style={[styles.themeCardLogo, { borderColor: item.tokens.border }]}
                  />
                  <Text
                    style={[
                      styles.themeCardName,
                      { color: item.tokens.text },
                    ]}
                    numberOfLines={1}
                  >
                    {item.name}
                  </Text>
                  <View
                    style={[
                      styles.themeAccentBar,
                      { backgroundColor: item.tokens.accent },
                    ]}
                  />
                </TouchableOpacity>
              );
            })}
          </View>
        </View>

        {/* Calendar & Week Start */}
        <View style={{ gap: SPACE.md }}>
          <View>
            <Text style={[styles.sectionTitle, { color: t.text }]}>Calendar</Text>
            <SegmentedControl
              items={[
                { label: 'Gregorian', value: 'Gregorian' },
                { label: 'Jalali', value: 'Jalali' },
              ]}
              value={calendarSys}
              onChange={onSettingsCalendarSystemChange}
              theme={t}
            />
          </View>

          <View>
            <Text style={[styles.sectionTitle, { color: t.text }]}>Week start</Text>
            <SegmentedControl
              items={[
                { label: 'Saturday', value: 'Saturday' },
                { label: 'Monday', value: 'Monday' },
                { label: 'Sunday', value: 'Sunday' },
              ]}
              value={weekStartDay}
              onChange={onSettingsWeekStartChange}
              theme={t}
            />
          </View>
        </View>

        {/* Pomodoro Timer */}
        <View style={[styles.settingsDivider, { borderTopColor: t.separator }]}>
          <Text style={[styles.sectionTitle, { color: t.text }]}>Pomodoro timer</Text>
          <Text style={[styles.muted, { color: t.textMuted }]}>
            Default duration, timer mode, and completion vibration
          </Text>

          <View style={{ gap: SPACE.sm }}>
            <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Default duration (minutes)</Text>
            <View style={styles.chipRow}>
              {[15, 25, 30, 45, 60].map((mins) => {
                const active = state.pomodoroMinutes === mins;
                return (
                  <TouchableOpacity
                    key={mins}
                    style={[
                      styles.chip,
                      {
                        backgroundColor: active ? t.selected : t.bg,
                        borderColor: active ? t.accent : t.border,
                      },
                    ]}
                    onPress={() => onPomodoroMinutesChange(mins)}
                  >
                    <Text style={[styles.chipText, { color: active ? t.accent : t.text }]}>
                      {mins}m
                    </Text>
                  </TouchableOpacity>
                );
              })}
            </View>
            <View style={styles.inlineRow}>
              <TextInput
                style={[
                  styles.input,
                  { flex: 1, color: t.text, backgroundColor: t.bg, borderColor: t.border },
                ]}
                keyboardType="number-pad"
                placeholder="Custom minutes (1–180)"
                placeholderTextColor={t.textMuted}
                value={customMinutesDraft}
                onChangeText={setCustomMinutesDraft}
              />
              <TouchableOpacity
                style={[styles.outlinePillBtn, { borderColor: t.border, backgroundColor: t.bg }]}
                onPress={() => {
                  const n = parseInt(customMinutesDraft, 10);
                  if (Number.isFinite(n) && n >= 1 && n <= 180) {
                    onPomodoroMinutesChange(n);
                    setState((s) => ({
                      ...s,
                      snackbar: { visible: true, message: `Default focus set to ${n}m` },
                    }));
                  }
                }}
              >
                <Text style={[styles.outlinePillText, { color: t.accent }]}>Set</Text>
              </TouchableOpacity>
            </View>

            <Text style={[styles.fieldLabel, { color: t.textMuted, marginTop: SPACE.xs }]}>
              Default mode
            </Text>
            <SegmentedControl
              items={[
                { label: 'Countdown', value: 'Countdown' },
                { label: 'Stopwatch', value: 'Stopwatch' },
              ]}
              value={state.pomodoroMode}
              onChange={onPomodoroModeChange}
              theme={t}
            />

            <View style={styles.switchRow}>
              <View style={{ flex: 1 }}>
                <Text style={[styles.fieldLabel, { color: t.text }]}>Completion vibration</Text>
                <Text style={[styles.smallMuted, { color: t.textMuted }]}>
                  Vibrate when countdown finishes
                </Text>
              </View>
              <Switch
                value={state.pomodoroAlert}
                onValueChange={onPomodoroAlertChange}
                trackColor={{ false: t.border, true: t.accent }}
              />
            </View>
          </View>
        </View>

        {/* Sync & Device */}
        <View style={[styles.settingsDivider, { borderTopColor: t.separator }]}>
          <Text style={[styles.sectionTitle, { color: t.text }]}>Sync (WebDAV)</Text>
          <Text style={[styles.muted, { color: t.textMuted }]}>
            Sync journal operations with any HTTPS WebDAV server (/takt layout, compatible with web v1)
          </Text>

          <View style={{ gap: SPACE.sm }}>
            <Text style={[styles.fieldLabel, { color: t.textMuted }]}>This device</Text>
            <View style={styles.inlineRow}>
              <TextInput
                style={[
                  styles.input,
                  { flex: 1, color: t.text, backgroundColor: t.bg, borderColor: t.border },
                ]}
                placeholder="Device name"
                placeholderTextColor={t.textMuted}
                value={deviceNameDraft}
                onChangeText={setDeviceNameDraft}
              />
              <TouchableOpacity
                style={[styles.outlinePillBtn, { borderColor: t.border, backgroundColor: t.bg }]}
                onPress={onSaveDeviceName}
              >
                <Text style={[styles.outlinePillText, { color: t.accent }]}>Rename</Text>
              </TouchableOpacity>
            </View>
            {!!deviceInfo.id && (
              <Text style={[styles.monoMuted, { color: t.textMuted }]} numberOfLines={1}>
                ID: {deviceInfo.id}
              </Text>
            )}

            <Text style={[styles.fieldLabel, { color: t.textMuted, marginTop: SPACE.xs }]}>
              Server URL
            </Text>
            <TextInput
              style={[styles.input, { color: t.text, backgroundColor: t.bg, borderColor: t.border }]}
              placeholder="https://dav.example.com/remote.php/dav/files/user"
              placeholderTextColor={t.textMuted}
              autoCapitalize="none"
              autoCorrect={false}
              keyboardType="url"
              value={webdav.baseUrl}
              onChangeText={(v) => setWebdav((w) => ({ ...w, baseUrl: v }))}
            />

            <View style={styles.inlineRow}>
              <View style={{ flex: 1, gap: 4 }}>
                <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Username</Text>
                <TextInput
                  style={[styles.input, { color: t.text, backgroundColor: t.bg, borderColor: t.border }]}
                  placeholder="user"
                  placeholderTextColor={t.textMuted}
                  autoCapitalize="none"
                  autoCorrect={false}
                  value={webdav.username}
                  onChangeText={(v) => setWebdav((w) => ({ ...w, username: v }))}
                />
              </View>
              <View style={{ flex: 1, gap: 4 }}>
                <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Password</Text>
                <TextInput
                  style={[styles.input, { color: t.text, backgroundColor: t.bg, borderColor: t.border }]}
                  placeholder="app password"
                  placeholderTextColor={t.textMuted}
                  secureTextEntry={true}
                  autoCapitalize="none"
                  autoCorrect={false}
                  value={webdav.password}
                  onChangeText={(v) => setWebdav((w) => ({ ...w, password: v }))}
                />
              </View>
            </View>

            <Text style={[styles.fieldLabel, { color: t.textMuted }]}>Root folder</Text>
            <TextInput
              style={[styles.input, { color: t.text, backgroundColor: t.bg, borderColor: t.border }]}
              placeholder="/takt"
              placeholderTextColor={t.textMuted}
              autoCapitalize="none"
              autoCorrect={false}
              value={webdav.rootPath}
              onChangeText={(v) => setWebdav((w) => ({ ...w, rootPath: v }))}
            />

            <View style={styles.switchRow}>
              <View style={{ flex: 1 }}>
                <Text style={[styles.fieldLabel, { color: t.text }]}>Auto-sync on open</Text>
                <Text style={[styles.smallMuted, { color: t.textMuted }]}>
                  Pull & push changes automatically at launch
                </Text>
              </View>
              <Switch
                value={webdav.autoSync}
                onValueChange={(val) => saveWebDavSettings({ ...webdav, autoSync: val })}
                trackColor={{ false: t.border, true: t.accent }}
              />
            </View>

            <View style={styles.rowGap}>
              <TouchableOpacity
                style={[styles.btn, { backgroundColor: t.accent, opacity: syncBusy ? 0.6 : 1 }]}
                disabled={syncBusy}
                onPress={onSyncNow}
              >
                <Text style={[styles.btnText, { color: t.onAccent }]}>
                  {syncBusy ? 'Syncing…' : 'Sync now'}
                </Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={[styles.outlinePillBtn, { borderColor: t.border, backgroundColor: t.bg, alignSelf: 'center' }]}
                disabled={syncBusy}
                onPress={onTestWebDav}
              >
                <Text style={[styles.outlinePillText, { color: t.accent }]}>Test connection</Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={[styles.outlinePillBtn, { borderColor: t.border, backgroundColor: t.bg, alignSelf: 'center' }]}
                onPress={() => {
                  saveWebDavSettings(webdav);
                  setSyncStatus({ msg: 'Sync settings saved.', isError: false });
                }}
              >
                <Text style={[styles.outlinePillText, { color: t.text }]}>Save</Text>
              </TouchableOpacity>
            </View>

            {syncStatus && (
              <Text
                style={[
                  styles.smallMuted,
                  { color: syncStatus.isError ? t.danger : t.stateDone, marginTop: 4 },
                ]}
              >
                {syncStatus.msg}
              </Text>
            )}
          </View>
        </View>

        {/* Workspace & Backup */}
        <View style={[styles.settingsDivider, { borderTopColor: t.separator }]}>
          <Text style={[styles.sectionTitle, { color: t.text }]}>Workspace & backup</Text>
          {summary && (
            <Text style={[styles.muted, { color: t.textMuted }]}>
              {summary.taskCount} tasks · {summary.projectCount} projects · {summary.planCount} plans · {summary.workSessionCount} focus sessions
            </Text>
          )}
          <TouchableOpacity
            style={[styles.outlinePillBtn, { borderColor: t.border, backgroundColor: t.bg, alignSelf: 'flex-start' }]}
            onPress={onExportBackup}
          >
            <Text style={[styles.outlinePillText, { color: t.accent }]}>Export JSON backup</Text>
          </TouchableOpacity>
        </View>
      </View>
    );
  }

  // ---- Pomodoro tab -------------------------------------------------------

  function renderPomodoroTab() {
    const { graphAppState, tasksAppState, calendarAppState } = state;
    const appState = graphAppState ?? tasksAppState ?? calendarAppState;
    if (!appState) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Loading pomodoro…</Text>
          </View>
        </ScrollView>
      );
    }

    const ref = coreRef.current;
    if (!ref) return null;
    const { storage, deviceId } = ref;

    const onPomodoroStartTask = (
      task: any,
      mode: TimerMode,
      targetMinutes: number,
    ) => {
      completedTimerRef.current = null;
      setFocusTimer({
        taskId: task.id,
        mode,
        targetMinutes,
        running: true,
        startedAtMs: Date.now(),
        accumulatedMs: 0,
      });
    };

    const onPomodoroToggleRunning = () => {
      setFocusTimer((prev) => {
        if (!prev) return prev;
        const now = Date.now();
        if (prev.running) {
          const live = prev.startedAtMs ? Math.max(0, now - prev.startedAtMs) : 0;
          return {
            ...prev,
            running: false,
            startedAtMs: undefined,
            accumulatedMs: prev.accumulatedMs + live,
          };
        }
        return { ...prev, running: true, startedAtMs: now };
      });
    };

    const onPomodoroChangeMode = (mode: TimerMode, targetMinutes: number) => {
      completedTimerRef.current = null;
      setFocusTimer((prev) => (prev ? { ...prev, mode, targetMinutes } : prev));
    };

    const onPomodoroStopAndLog = (minutes: number, note: string) => {
      const cur = focusTimer;
      if (!cur) return;
      const now = Date.now();
      const live = cur.running && cur.startedAtMs ? Math.max(0, now - cur.startedAtMs) : 0;
      const elapsedMs = Math.max(60000, cur.accumulatedMs + live);
      const startedAt = now - elapsedMs;
      setFocusTimer(undefined);
      completedTimerRef.current = null;
      Core.logWorkSession(
        storage,
        deviceId,
        cur.taskId,
        startedAt,
        now,
        note || 'Pomodoro session',
        now,
      ).then((res: any) => {
        if (!isOk(res)) {
          setState((s) => ({
            ...s,
            snackbar: { visible: true, message: `Log failed: ${res._0}` },
          }));
          return;
        }
        refreshSummary();
        refreshCalendarAppState();
        setState((s) => ({
          ...s,
          snackbar: { visible: true, message: `Logged ${minutes}m focus session` },
        }));
      });
    };

    const onPomodoroDiscard = () => {
      completedTimerRef.current = null;
      setFocusTimer(undefined);
    };

    return (
      <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
        <PomodoroScreen
          appState={appState}
          timer={focusTimer}
          defaultMinutes={state.pomodoroMinutes}
          defaultMode={state.pomodoroMode}
          onStartTask={onPomodoroStartTask}
          onToggleRunning={onPomodoroToggleRunning}
          onChangeMode={onPomodoroChangeMode}
          onStopAndLog={onPomodoroStopAndLog}
          onDiscard={onPomodoroDiscard}
        />
      </ScrollView>
    );
  }

  // ---- Plans & Projects tab -----------------------------------------------

  function renderPlansProjectsTab() {
    const { graphAppState, tasksAppState, calendarAppState } = state;
    const appState = graphAppState ?? tasksAppState ?? calendarAppState;
    if (!appState) {
      return (
        <ScrollView style={[styles.scroll, { backgroundColor: t.bg }]} contentContainerStyle={styles.scrollContent}>
          <View style={styles.center}>
            <Text style={[styles.text, { color: t.textMuted }]}>Loading plans & projects…</Text>
          </View>
        </ScrollView>
      );
    }

    const onAdvanceTasksTask = async (task: any) => {
      const ref2 = coreRef.current;
      if (!ref2) return;
      const { storage, deviceId } = ref2;
      const next = task.status === 'Done' ? 'Todo' : 'Done';
      const result = await Core.transitionTaskStatus(
        storage,
        deviceId,
        task.id,
        next,
        Date.now(),
      );
      if (!isOk(result)) {
        setState((s) => ({ ...s, error: `Transition failed: ${result._0}` }));
        return;
      }
      await refreshCalendarAppState();
    };

    const onOpenTasksTask = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onOpenTasksRowMenu = (task: any) => {
      pushScreen({view: 'TaskDetails', taskId: task.id});
    };

    const onAddProject = (name: string, onSuccess: () => void) => {
      const ref2 = coreRef.current;
      if (!ref2) return;
      const { storage, deviceId } = ref2;
      Core.createProject(storage, deviceId, name, t.accent, Date.now()).then((res: any) => {
        if (!isOk(res)) {
          setState((s) => ({ ...s, snackbar: { visible: true, message: `Project error: ${res._0}` } }));
          return;
        }
        refreshSummary();
        refreshCalendarAppState();
        setState((s) => ({ ...s, snackbar: { visible: true, message: 'Project created' } }));
        onSuccess();
      });
    };

    const onRenameProject = (project: any, name: string, onSuccess: () => void) => {
      const ref2 = coreRef.current;
      if (!ref2) return;
      const { storage, deviceId } = ref2;
      Core.renameProject(storage, deviceId, project.id, name, Date.now()).then((res: any) => {
        if (!isOk(res)) {
          setState((s) => ({ ...s, snackbar: { visible: true, message: `Rename error: ${res._0}` } }));
          return;
        }
        refreshCalendarAppState();
        setState((s) => ({ ...s, snackbar: { visible: true, message: 'Project renamed' } }));
        onSuccess();
      });
    };

    const onDeleteProject = (projectId: string, onSuccess: () => void) => {
      const ref2 = coreRef.current;
      if (!ref2) return;
      const { storage, deviceId } = ref2;
      Core.deleteProject(storage, deviceId, projectId, Date.now()).then((res: any) => {
        if (!isOk(res)) {
          setState((s) => ({ ...s, snackbar: { visible: true, message: `Delete error: ${res._0}` } }));
          return;
        }
        setPpDetail(undefined);
        refreshSummary();
        refreshCalendarAppState();
        setState((s) => ({ ...s, snackbar: { visible: true, message: 'Project deleted' } }));
        onSuccess();
      });
    };

    const onCreatePlan = (name: string, onCreated: (plan: any) => void) => {
      const ref2 = coreRef.current;
      if (!ref2) return;
      const { storage, deviceId } = ref2;
      Core.createPlan(storage, deviceId, name, undefined, Date.now()).then((res: any) => {
        if (!isOk(res)) {
          setState((s) => ({ ...s, snackbar: { visible: true, message: `Plan error: ${res._0}` } }));
          return;
        }
        refreshSummary();
        refreshCalendarAppState();
        setState((s) => ({ ...s, snackbar: { visible: true, message: 'Plan created' } }));
        onCreated(res._0);
      });
    };

    const onDeletePlan = (planId: string, onDeleted: () => void) => {
      const ref2 = coreRef.current;
      if (!ref2) return;
      const { storage, deviceId } = ref2;
      Core.deletePlan(storage, deviceId, planId, Date.now()).then((res: any) => {
        if (!isOk(res)) {
          setState((s) => ({ ...s, snackbar: { visible: true, message: `Delete error: ${res._0}` } }));
          return;
        }
        setPpDetail(undefined);
        refreshSummary();
        refreshCalendarAppState();
        setState((s) => ({ ...s, snackbar: { visible: true, message: 'Plan deleted' } }));
        onDeleted();
      });
    };

    const onAddTaskForProject = (projectId: string | null | undefined) => {
      openCreateTaskModal({ projectId: projectId ?? null });
    };

    const onShowProjectInGraph = (_projectId: string) => {
      setTab('Graph');
    };

    const calendarSys =
      state.settingsCalendarSystem === 'Jalali' ? 'Jalali' : 'Gregorian';

    return (
      <PlansProjectsScreen
        appState={appState}
        calendarSystem={calendarSys}
        segment={ppSegment}
        onChangeSegment={(s: 'PlansSegment' | 'ProjectsSegment') => setPpSegment(s)}
        detail={ppDetail}
        onOpenDetail={(d: any) => setPpDetail(d)}
        onCreateProject={onAddProject}
        onRenameProject={onRenameProject}
        onDeleteProject={onDeleteProject}
        onCreatePlan={onCreatePlan}
        onDeletePlan={onDeletePlan}
        onAdvanceState={onAdvanceTasksTask}
        onOpenTask={onOpenTasksTask}
        onOpenRowMenu={onOpenTasksRowMenu}
        onAddTaskForProject={onAddTaskForProject}
        onShowProjectInGraph={onShowProjectInGraph}
      />
    );
  }

  // ---- Components demo (M2) ----------------------------------------------

  function ComponentsDemo({ theme, onThemeChange }: { theme: ThemeInfo; onThemeChange: (t: ThemeInfo) => void }) {
    const [demoTasks, setDemoTasks] = React.useState<Array<{ id: string; title: string; status: string; scheduledDate: string | null }>>([]);
    const [sheetVisible, setSheetVisible] = React.useState(false);

    React.useEffect(() => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage } = ref;
      Core.replayWorkspace(storage).then((replayResult: any) => {
        if (isOk(replayResult)) {
          const tasks = (replayResult._0 as { liveTasks?: unknown[] }).liveTasks || [];
          setDemoTasks(
            tasks.map((t) => ({
              id: (t as { id: string }).id,
              title: (t as { title: string }).title,
              status: (t as { status: string }).status,
              scheduledDate: (t as { scheduledDate: string | null }).scheduledDate,
            })),
          );
        }
      });
    }, []);

    const statuses: string[] = ['Inbox', 'Todo', 'InProgress', 'Done', 'Cancelled'];

    const handleTaskToggle = (tt: YatlTask) => {
      const ref = coreRef.current;
      if (!ref) return;
      const { storage, deviceId } = ref;
      const next = tt.status === 'Done' || tt.status === 'Cancelled' ? 'Todo' : 'Done';
      Core.transitionTaskStatus(
        storage,
        deviceId,
        tt.id,
        next as 'Todo' | 'Done',
        Date.now(),
      ).then(() => {
        refreshSummary();
        setDemoTasks((prev) =>
          prev.map((t) => (t.id === tt.id ? { ...t, status: next } : t)),
        );
      });
    };

    return (
      <ScrollView style={styles.scroll} contentContainerStyle={{ ...styles.scrollContent, paddingBottom: 120 }}>
        <View style={styles.card}>
          <Text style={styles.sectionTitle}>Components demo (M2)</Text>
          <Text style={styles.muted}>
            All six components wired to real Core reads/writes. Theme:
            {theme.name}
          </Text>

          {/* Theme picker */}
          <Text style={styles.metaLabel}>Theme</Text>
          <SegmentedControl
            items={[
              { label: 'Kashi', value: 'kashi-light' },
              { label: 'Kavīr', value: 'kavir-light' },
              { label: 'Anār', value: 'anar-light' },
              { label: 'Goy', value: 'goy-light' },
            ]}
            value={theme.key}
            onChange={(v) => {
              const next = getTheme(v as ThemeId);
              onThemeChange(next);
            }}
            theme={theme.tokens}
          />

          {/* StateBox gallery */}
          <Text style={styles.metaLabel}>StateBox</Text>
          <View style={styles.rowGap}>
            {statuses.map((s) => (
              <View key={s} style={styles.stateBoxRow}>
                <StateBox status={s as 'Inbox'} theme={theme.tokens} />
                <Text style={styles.stateLabel}>{s}</Text>
              </View>
            ))}
          </View>

          {/* TaskRow list (real tasks from Core) */}
          <Text style={styles.metaLabel}>TaskRow (live tasks)</Text>
          {demoTasks.length === 0 ? (
            <EmptyState
              title="No tasks yet"
              copy="Create a sample task to see TaskRow in action."
              actionLabel="Create sample task"
              onAction={createSampleTask}
              theme={theme.tokens}
            />
          ) : (
            demoTasks.map((t) => (
              <TaskRow
                key={t.id}
                task={t as YatlTask}
                calendarSystem={(state.settingsCalendarSystem as any) || "Gregorian"}
                theme={theme.tokens}
                onToggleDone={handleTaskToggle}
                onChangeStatus={(tt, next) => {
                  const ref = coreRef.current;
                  if (!ref) return;
                  const { storage, deviceId } = ref;
                  Core.transitionTaskStatus(
                    storage,
                    deviceId,
                    tt.id,
                    next,
                    Date.now(),
                  ).then(() => {
                    refreshSummary();
                    setDemoTasks((prev) =>
                      prev.map((pt) => (pt.id === tt.id ? { ...pt, status: next } : pt)),
                    );
                  });
                }}
                onEdit={(tt) => {
                  // noop in demo
                }}
                onDelete={(tt) => {
                  // noop in demo
                }}
              />
            ))
          )}

          <View style={styles.rowGap}>
            <TouchableOpacity style={styles.btn} onPress={createSampleTask}>
              <Text style={styles.btnText}>Create sample task (Core write)</Text>
            </TouchableOpacity>
            <TouchableOpacity
              style={[styles.btn, { backgroundColor: theme.tokens.surface }]}
              onPress={() => setSheetVisible(true)}
              activeOpacity={0.7}
            >
              <Text style={[styles.btnText, { color: theme.tokens.accent }]}>Open BottomSheet</Text>
            </TouchableOpacity>
          </View>
        </View>

        {/* Snackbar */}
        {state.snackbar && (
          <Snackbar
            visible={state.snackbar.visible}
            message={state.snackbar.message}
            duration={4000}
            onDismiss={() => setState((s) => ({ ...s, snackbar: null }))}
            theme={theme.tokens}
          />
        )}

        {/* BottomSheet */}
        <BottomSheet
          visible={sheetVisible}
          onClose={() => setSheetVisible(false)}
          snapPoints={[0.6]}
          theme={theme.tokens}
        >
          <View style={styles.card}>
            <Text style={styles.sectionTitle}>BottomSheet</Text>
            <Text style={styles.muted}>
              Drag-to-dismiss requires react-native-gesture-handler (deferred).
              Tap × to close.
            </Text>
            <TouchableOpacity style={styles.btn} onPress={() => setSheetVisible(false)}>
              <Text style={styles.btnText}>Close</Text>
            </TouchableOpacity>
          </View>
        </BottomSheet>
      </ScrollView>
    );
  }
}

// ---- Bottom tab -----------------------------------------------------------

function BottomTab({
  name,
  label,
  active,
  badge,
  onPress,
  theme: t,
}: {
  name: TabName;
  label?: string;
  active: boolean;
  badge?: boolean;
  onPress: () => void;
  theme: ThemeTokens;
}) {
  return (
    <TouchableOpacity
      style={[
        styles.tabBtn,
        active && { backgroundColor: t.selected },
      ]}
      onPress={onPress}
      activeOpacity={0.75}
    >
      <View style={styles.tabLabelRow}>
        <Text
          style={[
            styles.tabText,
            active && styles.tabTextActive,
            { color: active ? t.accent : t.textMuted },
          ]}
          numberOfLines={1}
        >
          {label ?? name}
        </Text>
        {badge && <View style={[styles.tabDot, { backgroundColor: t.accent }]} />}
      </View>
    </TouchableOpacity>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#fff',
  },
  center: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
  },
  splashLogo: {
    width: 72,
    height: 72,
    borderRadius: 20,
    borderWidth: 1,
  },
  text: {
    fontSize: 15,
    fontFamily: FONT.regular,
    color: '#333',
  },
  error: {
    fontSize: 15,
    fontFamily: FONT.medium,
    textAlign: 'center',
    marginBottom: SPACE.md,
  },
  retryBtn: {
    marginTop: SPACE.md,
    paddingHorizontal: SPACE.lg,
    paddingVertical: SPACE.sm,
    borderRadius: RADIUS.sm,
    borderWidth: BORDER.control,
  },
  retryText: {
    fontSize: 14,
    fontFamily: FONT.semibold,
  },
  card: {
    margin: SPACE.lg,
    padding: SPACE.lg,
    borderRadius: RADIUS.md,
    borderWidth: 1,
  },
  sectionTitle: {
    fontSize: 16,
    fontFamily: FONT.semibold,
    letterSpacing: -0.2,
    marginBottom: SPACE.xs,
  },
  muted: {
    fontSize: 13,
    fontFamily: FONT.regular,
    marginBottom: SPACE.md,
  },
  btn: {
    marginVertical: SPACE.xs,
    paddingHorizontal: SPACE.md,
    paddingVertical: 10,
    borderRadius: RADIUS.sm,
    alignSelf: 'flex-start',
  },
  btnText: {
    fontSize: 13,
    color: '#ffffff',
    fontFamily: FONT.semibold,
  },
  outlinePillBtn: {
    paddingHorizontal: SPACE.md,
    paddingVertical: 9,
    borderRadius: RADIUS.sm,
    borderWidth: 1,
  },
  outlinePillText: {
    fontSize: 13,
    fontFamily: FONT.medium,
  },

  // Theme picker grid in Settings
  themeGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: SPACE.sm,
  },
  themeCard: {
    width: '48%',
    borderRadius: RADIUS.md,
    padding: SPACE.md,
    alignItems: 'center',
    gap: SPACE.xs,
  },
  themeCardLogo: {
    width: 44,
    height: 44,
    borderRadius: 12,
    borderWidth: 1,
  },
  themeCardName: {
    fontSize: 13,
    fontFamily: FONT.semibold,
  },
  themeAccentBar: {
    width: 28,
    height: 3,
    borderRadius: 2,
    marginTop: 2,
  },

  // Components demo
  rowGap: {
    flexDirection: 'row',
    gap: SPACE.sm,
    marginVertical: SPACE.sm,
    flexWrap: 'wrap',
  },
  stateBoxRow: {
    alignItems: 'center',
    gap: SPACE.sm,
  },
  stateLabel: {
    fontSize: 12,
    fontFamily: FONT.regular,
    minWidth: 70,
  },
  metaLabel: {
    fontSize: 12,
    fontFamily: FONT.semibold,
    marginTop: SPACE.md,
    marginBottom: SPACE.xs,
  },

  // Top bar
  topBar: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: SPACE.lg,
    paddingVertical: 10,
    borderBottomWidth: 1,
  },
  logoBtn: {
    padding: 2,
  },
  logoImage: {
    width: 36,
    height: 36,
    borderRadius: 10,
    borderWidth: 1,
  },
  tabTitle: {
    fontSize: 16,
    fontFamily: FONT.semibold,
    letterSpacing: -0.2,
  },
  topBarActions: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: SPACE.sm,
  },
  topAddBtn: {
    width: 36,
    height: 36,
    borderRadius: 10,
    alignItems: 'center',
    justifyContent: 'center',
  },
  topAddText: {
    fontSize: 22,
    fontFamily: FONT.bold,
    lineHeight: 24,
  },
  iconPillBtn: {
    width: 36,
    height: 36,
    borderRadius: 10,
    borderWidth: 1,
    alignItems: 'center',
    justifyContent: 'center',
  },
  menuText: {
    fontSize: 18,
    fontFamily: FONT.semibold,
    lineHeight: 20,
  },
  calModeBar: {
    paddingHorizontal: SPACE.md,
    paddingVertical: SPACE.sm,
    borderBottomWidth: 1,
  },
  fieldLabel: {
    fontSize: 13,
    fontFamily: FONT.medium,
  },
  smallMuted: {
    fontSize: 12,
    fontFamily: FONT.regular,
  },
  monoMuted: {
    fontSize: 11,
    fontFamily: FONT.mono,
  },
  input: {
    borderWidth: 1,
    borderRadius: RADIUS.sm,
    paddingHorizontal: SPACE.md,
    paddingVertical: 9,
    fontSize: 14,
    fontFamily: FONT.regular,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: SPACE.xs,
  },
  chip: {
    paddingHorizontal: 12,
    paddingVertical: 7,
    borderRadius: RADIUS.pill,
    borderWidth: 1,
  },
  chipText: {
    fontSize: 13,
    fontFamily: FONT.medium,
  },
  inlineRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: SPACE.sm,
  },
  switchRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: SPACE.md,
    paddingVertical: SPACE.xs,
  },
  settingsDivider: {
    borderTopWidth: 1,
    paddingTop: SPACE.lg,
  },
  inlineError: {
    fontSize: 13,
    fontFamily: FONT.medium,
  },
  modalActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    alignItems: 'center',
    gap: SPACE.sm,
    marginTop: SPACE.xs,
  },

  // Tab content
  tabContent: {
    flex: 1,
  },
  scroll: {
    flex: 1,
  },
  scrollContent: {
    paddingBottom: 88,
  },

  // Bottom bar
  bottomBar: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    height: 64,
    paddingHorizontal: SPACE.xs,
    borderTopWidth: 1,
    paddingBottom: Platform.OS === 'android' ? 2 : 0,
  },
  tabBtn: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: 9,
    paddingHorizontal: 4,
    borderRadius: RADIUS.md,
    minHeight: 40,
  },
  tabLabelRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
  },
  tabDot: {
    width: 6,
    height: 6,
    borderRadius: 3,
  },
  tabText: {
    fontSize: 12,
    fontFamily: FONT.medium,
  },
  tabTextActive: {
    fontFamily: FONT.semibold,
  },
  fab: {
    width: TOUCH_TARGET,
    height: TOUCH_TARGET,
    borderRadius: 16,
    alignItems: 'center',
    justifyContent: 'center',
    elevation: 4,
    shadowColor: '#000',
    shadowOpacity: 0.16,
    shadowRadius: 8,
    shadowOffset: { width: 0, height: 3 },
  },
  fabText: {
    fontSize: 24,
    color: '#ffffff',
    fontFamily: FONT.bold,
    lineHeight: 26,
  },

  // Stack screens
  stackScreen: {
    flex: 1,
  },
  stackHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: SPACE.md,
    paddingHorizontal: SPACE.lg,
    paddingVertical: 10,
    borderBottomWidth: 1,
  },
  backText: {
    fontSize: 22,
    fontFamily: FONT.semibold,
    lineHeight: 24,
  },
  stackTitle: {
    fontSize: 17,
    fontFamily: FONT.semibold,
    letterSpacing: -0.2,
  },
});
