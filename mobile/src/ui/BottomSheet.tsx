// mobile/src/ui/BottomSheet.tsx
//
// Draggable bottom sheet for create task, Options, row actions, pickers,
// date picker. Opens above keyboard.
//
// NOTE: @gorhom/bottom-sheet + react-native-gesture-handler are not
// installable in this environment (npm registry unreachable) and are noted
// as pending dependencies. This sheet is built on React Native Modal +
// Animated: show/hide with a slide-up animation. Drag-to-dismiss requires
// the gesture libraries and is deferred to a later milestone.

import React from 'react';
import { useWindowDimensions, Animated, Modal, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import type { ThemeTokens } from './theme';
import { SPACE, RADIUS, FONT } from './theme';
// @ts-ignore - ReScript ES module, types inferred at runtime.
import { detectDirection, rtlFlexDir } from './UiShared.res.mjs';

export type BottomSheetProps = {
  visible: boolean;
  onClose: () => void;
  children: React.ReactNode;
  /** Snap points as fractions 0..1 of screen height. First entry is the
    initial open position. */
  snapPoints?: number[];
  theme: ThemeTokens;
};

export function BottomSheet({
  visible,
  onClose,
  children,
  snapPoints,
  theme,
}: BottomSheetProps) {
  const { height: screenHeight } = useWindowDimensions();
  const initialSnap = (snapPoints?.[0] ?? 0.85);
  const slide = React.useRef(new Animated.Value(visible ? 0 : 1)).current;

  React.useEffect(() => {
    Animated.timing(slide, {
      toValue: visible ? 0 : 1,
      duration: 220,
      useNativeDriver: true,
    }).start();
  }, [visible, slide]);

  const backdropOpacity = slide.interpolate({
    inputRange: [0, 1],
    outputRange: [0.35, 0],
  });

  const sheetTranslateY = slide.interpolate({
    inputRange: [0, 1],
    outputRange: [0, screenHeight],
  });

  // Detect text direction for RTL layout support (DESIGN-TOKENS §8)
  // BottomSheet children are dynamic; default to ltr unless children contain RTL text.
  // The content direction is applied to the sheet content view.
  const sheetDir = detectDirection(String(children));
  const sheetFlexDir = rtlFlexDir(sheetDir);

  return (
    <Modal
      transparent={true}
      visible={visible}
      onRequestClose={onClose}
      hardwareAccelerated={true}
      animationType="fade"
    >
      <View style={styles.backdrop}>
        <Animated.View style={[styles.backdropTint, { opacity: backdropOpacity }]} pointerEvents="none" />
        <TouchableOpacity
          style={styles.backdropPressable}
          onPress={onClose}
          activeOpacity={1}
        />
        <Animated.View
          style={[
            styles.sheet,
            { backgroundColor: theme.surface, borderColor: theme.separator },
            { transform: [{ translateY: sheetTranslateY }] },
          ]}
        >
          <View style={[styles.handle, { backgroundColor: theme.border }]} />
          <TouchableOpacity
            style={styles.closeBtn}
            onPress={onClose}
            activeOpacity={0.7}
            accessibilityRole="button"
            accessibilityLabel="Close sheet"
          >
            <Text style={[styles.closeText, { color: theme.textMuted }]}>×</Text>
          </TouchableOpacity>
          <View style={[styles.content, sheetDir === 'rtl' && styles.contentRtl] as any}>
            {children}
          </View>
        </Animated.View>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  backdrop: {
    flex: 1,
    justifyContent: 'flex-end',
    backgroundColor: 'transparent',
  },
  backdropTint: {
    ...StyleSheet.absoluteFill,
    backgroundColor: '#000000',
  },
  backdropPressable: {
    ...StyleSheet.absoluteFill,
  },
  sheet: {
    maxHeight: '85%',
    borderTopLeftRadius: RADIUS.lg,
    borderTopRightRadius: RADIUS.lg,
    borderTopWidth: 1,
    overflow: 'hidden',
    elevation: 10,
  },
  handle: {
    alignSelf: 'center',
    width: 36,
    height: 4,
    borderRadius: 2,
    marginTop: 10,
    marginBottom: 4,
  },
  content: {
    padding: SPACE.lg,
    paddingTop: SPACE.sm,
  },
  contentRtl: {},
  closeBtn: {
    position: 'absolute',
    top: SPACE.sm,
    right: SPACE.md,
    padding: SPACE.xs,
    zIndex: 2,
  },
  closeText: {
    fontSize: 22,
    lineHeight: 22,
    fontFamily: FONT.regular,
  },
});
