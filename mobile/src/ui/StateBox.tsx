// mobile/src/ui/StateBox.tsx
//
// Renders a single task state glyph (☐ TODO / ◪ DOING / ☑ DONE) plus the
// blocked marker (⧗). Touch target is 48×48 dp even though the glyph is
// smaller (DESIGN-TOKENS: 48 dp minimum touch target).
//
// Emits state-change intent to the parent; the parent applies the Core
// transition (Commands.planUpdateTask → SQLiteBridge). No domain logic here.
//
// Glyphs (custom, identical everywhere per DESIGN-TOKENS §1):
//   ☐ U+2610 TODO / Inbox
//   ◪ U+25EA DOING / InProgress
//   ☑ U+2611 DONE / Cancelled (terminal, shown muted)
//   ⧗ U+29D7 blocked overlay

import React from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import type { ThemeTokens } from './theme';

export type TaskStatus = 'Inbox' | 'Todo' | 'InProgress' | 'Done' | 'Cancelled';

const GLYPH: Record<TaskStatus, string> = {
  Inbox: '\u2610', // ☐
  Todo: '\u2610', // ☐
  InProgress: '\u25EA', // ◪
  Done: '\u2611', // ☑
  Cancelled: '\u2611', // ☑ (terminal; muted by parent via opacity if desired)
};

export type StateBoxProps = {
  status: TaskStatus;
  /** Adds the ⧗ blocked marker and a dashed-blocked look. */
  blocked?: boolean;
  disabled?: boolean;
  onPress?: () => void;
  /** Glyph font size in dp. Container stays 48×48 dp regardless. */
  size?: number;
  theme: ThemeTokens;
  /** Text direction: 'ltr' (default) or 'rtl'. Flips blocked marker position. */
  dir?: 'ltr' | 'rtl';
};

const BLOCKED = '\u29D7'; // ⧗

export function StateBox({
  status,
  blocked = false,
  disabled = false,
  onPress,
  size = 20,
  theme,
  dir = 'ltr',
}: StateBoxProps) {
  const isDone = status === 'Done' || status === 'Cancelled';
  const isDoing = status === 'InProgress';
  const glyphColor = isDone
    ? theme.stateDone
    : isDoing
      ? theme.stateDoing
      : theme.stateTodo;

  const handlePress = () => {
    if (!disabled && onPress) {
      onPress();
    }
  };

  return (
    <TouchableOpacity
      style={[
        styles.container,
        { width: 48, height: 48 },
        disabled && styles.disabled,
        blocked && styles.blocked,
      ]}
      onPress={handlePress}
      disabled={disabled}
      activeOpacity={0.75}
      accessibilityRole="button"
      accessibilityLabel={`Task status: ${status}${blocked ? ', blocked' : ''}`}
    >
      <View style={styles.glyphContainer}>
        <Text
          style={[
            styles.glyph,
            { fontSize: size, lineHeight: size, color: glyphColor },
            blocked && { color: theme.blocked },
            disabled && styles.disabledGlyph,
          ]}
        >
          {GLYPH[status]}
        </Text>
        {blocked && (
          <Text
            style={[
              styles.blockedMarker,
              dir === 'rtl' ? { right: undefined, left: 2 } : { right: 2 },
            ]}
          >
            {BLOCKED}
          </Text>
        )}
      </View>
    </TouchableOpacity>
  );
}

const styles = StyleSheet.create({
  container: {
    justifyContent: 'center',
    alignItems: 'center',
    backgroundColor: 'transparent',
    borderWidth: 0,
  },
  disabled: {
    opacity: 0.4, // DESIGN-TOKENS: Disabled 40% opacity
  },
  glyphContainer: {
    position: 'relative',
    justifyContent: 'center',
    alignItems: 'center',
  },
  glyph: {
    textAlign: 'center',
  },
  blocked: {
    // extra room so the ⧗ marker does not clip
  },
  blockedMarker: {
    position: 'absolute',
    top: 2,
    right: 2,
    fontSize: 10,
    lineHeight: 10,
  },
  disabledGlyph: {
    opacity: 0.5,
  },
});
