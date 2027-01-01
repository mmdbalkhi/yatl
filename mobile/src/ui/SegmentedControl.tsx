// mobile/src/ui/SegmentedControl.tsx
//
// Exclusive segment selector (role="tablist"). Used for calendar mode
// (Day/Week/Month), calendar system (Gregorian/Jalali), status filter,
// graph scope (Connected/All).
//
// DESIGN-TOKENS: active segment = `surface` fill + `text`; inactive =
// transparent + `textMuted`. Hairline separator via container border color
// (`separator`).

import React from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import type { ThemeTokens } from './theme';
import { RADIUS, BORDER, FONT } from './theme';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { detectDirection, rtlFlexDir } from './UiShared.res.mjs';

export type SegmentedControlProps = {
  items: { label: string; value: string }[];
  value: string;
  onChange: (value: string) => void;
  disabled?: boolean;
  theme: ThemeTokens;
};

export function SegmentedControl({
  items,
  value,
  onChange,
  disabled = false,
  theme,
}: SegmentedControlProps) {
  const handlePress = (itemValue: string) => {
    if (disabled) return;
    onChange(itemValue);
  };

  // Detect text direction from the first item label for RTL support (DESIGN-TOKENS §8)
  const firstLabel = items.length > 0 ? items[0].label : '';
  const dir = detectDirection(firstLabel);
  const flexDir = rtlFlexDir(dir);

  return (
    <View style={[
      styles.container,
      {
        backgroundColor: theme.bg,
        borderColor: theme.separator,
        flexDirection: flexDir,
      },
    ]}>
      {items.map((item) => {
        const isActive = item.value === value;
        return (
          <TouchableOpacity
            key={item.value}
            style={[
              styles.segment,
              isActive && {
                backgroundColor: theme.surface,
                borderColor: theme.separator,
                borderWidth: 1,
                elevation: 1,
              },
              disabled && styles.disabled,
            ]}
            onPress={() => handlePress(item.value)}
            disabled={disabled}
            activeOpacity={0.7}
            accessibilityRole="radio"
            aria-checked={isActive}
            accessibilityLabel={item.label}
          >
            <Text
              style={[
                styles.text,
                isActive
                  ? { ...styles.textActive, color: theme.accent }
                  : { ...styles.textInactive, color: theme.textMuted },
                disabled && styles.textDisabled,
              ]}
            >
              {item.label}
            </Text>
          </TouchableOpacity>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flexDirection: 'row',
    borderRadius: RADIUS.md,
    borderWidth: BORDER.control,
    padding: 3,
    gap: 2,
  },
  segment: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: 8,
    paddingHorizontal: 10,
    borderRadius: RADIUS.sm,
    minWidth: 56,
  },
  disabled: {
    opacity: 0.4,
  },
  text: {
    fontSize: 13,
    fontFamily: FONT.medium,
    textAlign: 'center',
  },
  textActive: {
    fontFamily: FONT.semibold,
  },
  textInactive: {},
  textDisabled: {
    opacity: 0.5,
  },
});
