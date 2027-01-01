// Barrel export for the React Native presentation layer UI components.
//
// These are new React Native components (not ports of web components),
// authored to integrate with the ReScript shell in mobile/src/MobileShell.res.
// ReScript modules are compiled to .res.mjs and consumed via ES module imports.

export { StateBox, type StateBoxProps, type TaskStatus } from './StateBox';
export { SegmentedControl, type SegmentedControlProps } from './SegmentedControl';
export { EmptyState, type EmptyStateProps } from './EmptyState';
export { Snackbar, type SnackbarProps } from './Snackbar';
export { BottomSheet, type BottomSheetProps } from './BottomSheet';
export {
  TaskRow,
  type TaskRowProps,
  type YatlTask,
  type TaskDerivation,
  type TaskPriority,
} from './TaskRow';

// ReScript UI components (ported one-to-one from blueprint).
// ReScript compiles .res → .res.mjs with named exports (no default export).
// @ts-ignore - ReScript ES module, types inferred at runtime.
export { make as CalendarView } from './MobileCalendarView.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
export { make as TaskListView } from './MobileTaskListView.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
export { make as TaskDetailsView } from './TaskDetailsView.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
export { make as TaskDagView } from './MobileTaskDagView.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import * as Icons from './Icons.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import * as UiShared from './UiShared.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import * as Theme from './MobileTheme.res.mjs';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import * as Font from './Font.res.mjs';
export { Icons, UiShared, Theme, Font };

// TypeScript theme (theme.ts) exports used by App.tsx.
export {
  THEMES,
  getTheme,
  DEFAULT_THEME,
  FONT,
  plexFont,
  type ThemeId,
  type ThemeInfo,
  type ThemeTokens,
} from './theme';
export { SPACE, RADIUS, BORDER, TOUCH_TARGET } from './theme';
export { THEME_LOGOS, getThemeLogo } from './themeLogos';
