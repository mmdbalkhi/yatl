// mobile/src/ui/EmptyState.tsx
//
// Single-line title + optional secondary copy + one action button.
// Variants: first run ("No tasks yet" / "Add task"), no match
// ("No tasks match" / "Clear filter"), all done ("Everything is done"),
// graph empty ("No dependencies yet" / "Go to Tasks").
//
// DESIGN-TOKENS: EmptyState pattern — one line and one action.

import React from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import type { ThemeTokens } from './theme';
import { SPACE, RADIUS, FONT, plexFont } from './theme';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { detectDirection, rtlFlexDir } from './UiShared.res.mjs';

export type EmptyStateProps = {
  title: string;
  copy?: string;
  actionLabel?: string;
  onAction?: () => void;
  theme: ThemeTokens;
};

export function EmptyState({
  title,
  copy,
  actionLabel,
  onAction,
  theme,
}: EmptyStateProps) {
  const dir = detectDirection(title);

  return (
    <View style={[
      styles.container,
      { backgroundColor: theme.surface, borderColor: theme.separator },
    ]}>
      <Text style={[styles.title, { color: theme.text, fontFamily: plexFont('semibold', dir === 'rtl') }]}>{title}</Text>
      {copy && (
        <Text style={[styles.copy, { color: theme.textMuted, fontFamily: plexFont('regular', detectDirection(copy) === 'rtl') }]}>{copy}</Text>
      )}
      {actionLabel && onAction ? (
        <TouchableOpacity
          style={[styles.action, { backgroundColor: theme.accent }]}
          onPress={onAction}
          activeOpacity={0.7}
          accessibilityRole="button"
          accessibilityLabel={actionLabel}
        >
          <Text style={[styles.actionText, { color: theme.onAccent }]}>
            {actionLabel}
          </Text>
        </TouchableOpacity>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    padding: SPACE.xl,
    paddingHorizontal: SPACE.lg,
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: RADIUS.md,
    borderWidth: 1,
  },
  title: {
    fontSize: 16,
    fontFamily: FONT.semibold,
    marginBottom: SPACE.sm,
    textAlign: 'center',
  },
  copy: {
    fontSize: 13,
    fontFamily: FONT.regular,
    marginBottom: SPACE.lg,
    lineHeight: 19,
    textAlign: 'center',
  },
  action: {
    marginTop: SPACE.sm,
    paddingHorizontal: SPACE.lg,
    paddingVertical: 10,
    borderRadius: RADIUS.sm,
  },
  actionText: {
    fontSize: 14,
    fontFamily: FONT.semibold,
    textAlign: 'center',
  },
});
