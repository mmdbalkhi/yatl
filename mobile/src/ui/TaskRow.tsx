// mobile/src/ui/TaskRow.tsx
//
// Single task row: state box, title, meta (date, project, blocked count),
// actions (focus, edit, delete). Long-press opens the row sheet (M5).
// Not multi-select.
//
// Presentation only: state changes are reported to the parent via callbacks;
// the parent applies the Core transition. No domain logic here.

import React from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import type { ThemeTokens } from './theme';
import { SPACE, RADIUS, TOUCH_TARGET, FONT, plexFont } from './theme';
import { StateBox } from './StateBox';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { detectDirection, rtlFlexDir } from './UiShared.res.mjs';

export type TaskStatus = 'Inbox' | 'Todo' | 'InProgress' | 'Done' | 'Cancelled';

export type TaskPriority = 'Low' | 'Medium' | 'High' | 'Urgent';

export type YatlTask = {
  id: string;
  title: string;
  description: string;
  status: TaskStatus;
  priority: TaskPriority;
  scheduledDate: string | null; // YYYY-MM-DD
  dueDate: string | null;
  projectId: string | null;
};

export type TaskDerivation = {
  taskId: string;
  isBlocked: boolean;
  isOverdue: boolean;
  overdueDays: number;
  earliestEligibleDate: string | null;
  conflicts: Array<{ kind: string; message: string }>;
};

export type TaskRowProps = {
  task: YatlTask;
  projectName?: string;
  derivation?: TaskDerivation;
  calendarSystem: 'Gregorian' | 'Jalali';
  busy?: boolean;
  onToggleDone: (task: YatlTask) => void;
  onChangeStatus: (task: YatlTask, nextStatus: TaskStatus) => void;
  onEdit: (task: YatlTask) => void;
  onDelete: (task: YatlTask) => void;
  onStartFocus?: (task: YatlTask) => void;
  theme: ThemeTokens;
};

const STATUS_LABEL: Record<TaskStatus, string> = {
  Inbox: 'Inbox',
  Todo: 'Todo',
  InProgress: 'In Progress',
  Done: 'Done',
  Cancelled: 'Cancelled',
};

export function TaskRow({
  task,
  projectName,
  derivation,
  calendarSystem = 'Gregorian',
  busy = false,
  onToggleDone,
  onChangeStatus,
  onEdit,
  onDelete,
  onStartFocus,
  theme,
}: TaskRowProps) {
  const drv = derivation;
  const isDone = task.status === 'Done' || task.status === 'Cancelled';
  const isBlocked = drv?.isBlocked ?? false;
  const isOverdue = drv?.isOverdue ?? false;

  // Detect text direction for RTL layout support (DESIGN-TOKENS §8)
  const dir = detectDirection(task.title);
  const flexDir = rtlFlexDir(dir);

  const dateText = task.scheduledDate ?? null;
  const metaParts: string[] = [];
  if (projectName) metaParts.push(projectName);
  if (dateText) metaParts.push(dateText);
  if (isBlocked) metaParts.push('Blocked');
  if (isOverdue) metaParts.push(`Overdue ${drv?.overdueDays ?? 0}d`);

  const handleToggleDone = () => {
    if (busy) return;
    onToggleDone(task);
  };

  return (
    <View style={[
      styles.row,
      {
        backgroundColor: theme.surface,
        borderColor: theme.separator,
        flexDirection: flexDir,
      },
    ]}>
      <StateBox
        status={task.status}
        blocked={isBlocked}
        disabled={busy}
        onPress={handleToggleDone}
        size={18}
        theme={theme}
        dir={dir}
      />
      <View style={styles.body}>
        <TouchableOpacity
          style={styles.titleBtn}
          onPress={() => {
            if (!busy) onEdit(task);
          }}
          disabled={busy}
          activeOpacity={0.7}
        >
          <Text
            style={[
              styles.title,
              isDone && styles.titleDone,
              { color: isDone ? theme.textMuted : theme.text, fontFamily: plexFont('semibold', dir === 'rtl') },
              dir === 'rtl' && { textAlign: 'right' },
            ]}
          >
            {task.title}
          </Text>
        </TouchableOpacity>
        {task.description ? (
          <Text
            style={[
              styles.desc,
              { color: theme.textMuted, fontFamily: plexFont('regular', detectDirection(task.description) === 'rtl') },
            ]}
          >
            {task.description}
          </Text>
        ) : null}
        <View style={styles.meta}>
          {metaParts.map((part, i) => (
            <React.Fragment key={part}>
              <Text style={[styles.metaItem, { color: theme.textMuted }]}>{part}</Text>
              {i < metaParts.length - 1 && <Text style={styles.sep}>·</Text>}
            </React.Fragment>
          ))}
        </View>
      </View>
      <View style={styles.actions}>
        {onStartFocus && !isDone && !busy && (
          <TouchableOpacity
            style={styles.btn}
            onPress={() => onStartFocus(task)}
            activeOpacity={0.7}
            accessibilityLabel={`Start focus for ${task.title}`}
          >
            <Text style={[styles.btnText, { color: theme.accent }]}>Focus</Text>
          </TouchableOpacity>
        )}
        <TouchableOpacity
          style={styles.btn}
          onPress={() => {
            if (!busy) onEdit(task);
          }}
          disabled={busy}
          activeOpacity={0.7}
          accessibilityLabel={`Edit ${task.title}`}
        >
          <Text style={[styles.btnText, { color: theme.accent }]}>Edit</Text>
        </TouchableOpacity>
        <TouchableOpacity
          style={styles.btn}
          onPress={() => {
            if (!busy) onDelete(task);
          }}
          disabled={busy}
          activeOpacity={0.7}
          accessibilityLabel={`Delete ${task.title}`}
        >
          <Text style={[styles.btnText, { color: theme.danger }]}>Delete</Text>
        </TouchableOpacity>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: SPACE.sm,
    paddingHorizontal: SPACE.md,
    paddingVertical: SPACE.md,
    minHeight: TOUCH_TARGET,
    borderRadius: RADIUS.row,
    borderWidth: 1,
    marginBottom: SPACE.sm,
  },
  body: {
    flex: 1,
    minWidth: 0,
  },
  titleBtn: {
    marginBottom: 2,
  },
  title: {
    fontSize: 15,
    fontFamily: FONT.semibold,
    letterSpacing: -0.1,
  },
  titleDone: {
    textDecorationLine: 'line-through',
  },
  desc: {
    fontSize: 13,
    fontFamily: FONT.regular,
    marginTop: 2,
    lineHeight: 18,
  },
  meta: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: SPACE.xs,
    marginTop: SPACE.xs,
  },
  metaItem: {
    fontSize: 12,
    fontFamily: FONT.mono,
  },
  sep: {
    fontSize: 12,
    fontFamily: FONT.regular,
  },
  actions: {
    flexDirection: 'row',
    gap: SPACE.xs,
    alignItems: 'center',
  },
  btn: {
    paddingHorizontal: SPACE.sm,
    paddingVertical: SPACE.xs,
    borderRadius: RADIUS.sm,
    minWidth: 44,
    alignItems: 'center',
  },
  btnText: {
    fontSize: 12,
    fontFamily: FONT.semibold,
  },
});
