// mobile/src/ui/Snackbar.tsx
//
// Ephemeral bottom notification (~5 s) with an "Undo" action. Shown after
// state changes, dependency removal, delete. Dismissable; undo reverses the
// last mutation via Core (wired by the parent).
//
// Self-manages an auto-dismiss timer when `visible` becomes true.

import React from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import type { ThemeTokens } from './theme';
import { SPACE, RADIUS, BORDER, FONT, plexFont } from './theme';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { detectDirection, rtlFlexDir } from './UiShared.res.mjs';

export type SnackbarProps = {
  visible: boolean;
  message: string;
  onUndo?: () => void;
  /** Auto-dismiss delay in ms (default 5000 per INTERACTIONS.md). */
  duration?: number;
  onDismiss?: () => void;
  theme: ThemeTokens;
};

export function Snackbar({
  visible,
  message,
  onUndo,
  duration = 5000,
  onDismiss,
  theme,
}: SnackbarProps) {
  const timerRef = React.useRef<ReturnType<typeof setTimeout> | null>(null);

  React.useEffect(() => {
    if (timerRef.current) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    if (visible && duration > 0) {
      timerRef.current = setTimeout(() => {
        onDismiss?.();
      }, duration);
    }
    return () => {
      if (timerRef.current) {
        clearTimeout(timerRef.current);
        timerRef.current = null;
      }
    };
  }, [visible, duration, onDismiss]);

  if (!visible) return null;

  // Detect text direction for RTL layout support (DESIGN-TOKENS §8)
  const dir = detectDirection(message);
  const flexDir = rtlFlexDir(dir);

  return (
    <View
      style={[
        styles.container,
        {
          backgroundColor: theme.surface,
          borderColor: theme.separator,
          borderTopWidth: BORDER.hairline,
        },
      ]}
    >
      <View style={[styles.row, { flexDirection: flexDir }]}>
        <Text
          style={[
            styles.message,
            { color: theme.text, fontFamily: plexFont('medium', dir === 'rtl') },
            dir === 'rtl' && { textAlign: 'right' },
          ]}
        >
          {message}
        </Text>
        {onUndo ? (
          <TouchableOpacity
            style={styles.undoBtn}
            onPress={onUndo}
            activeOpacity={0.7}
            accessibilityRole="button"
            accessibilityLabel="Undo"
          >
            <Text style={[styles.undoText, { color: theme.accent }]}>Undo</Text>
          </TouchableOpacity>
        ) : null}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    position: 'absolute',
    bottom: SPACE.lg,
    left: SPACE.lg,
    right: SPACE.lg,
    paddingHorizontal: SPACE.lg,
    paddingVertical: SPACE.md,
    borderRadius: RADIUS.md,
    borderWidth: BORDER.control,
    alignSelf: 'center',
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    elevation: 6,
    shadowColor: '#000',
    shadowOpacity: 0.14,
    shadowRadius: 12,
    shadowOffset: { width: 0, height: 4 },
  },
  row: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    width: '100%',
  },
  message: {
    fontSize: 13,
    fontFamily: FONT.medium,
    flex: 1,
    marginRight: SPACE.sm,
  },
  undoBtn: {
    paddingHorizontal: SPACE.sm,
    paddingVertical: SPACE.xs,
    borderRadius: RADIUS.sm,
  },
  undoText: {
    fontSize: 12,
    fontFamily: FONT.semibold,
  },
});
