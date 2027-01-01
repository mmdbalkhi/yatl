// mobile/src/ui/theme.ts
//
// Design-token mapping for the 8 Persian Landscapes themes.
//
// Mirrors src/UI/Theme.res (Kashi/Kavir/Anar/Goy × light/dark) and the
// per-theme color values in src/index.css. Derived semantic tokens follow
// DESIGN-TOKENS.md. `mix(a, b, t)` blends `a` `t` of the way toward `b`.
//
// NOTE: src/UI/Theme.res only exposes 4 swatches per theme
// (swatchBg/surface/accent/ink). The status colors (done/progress/danger)
// used for stateDone/stateDoing/danger live in src/index.css and are mapped
// here. No Core modules are modified.

export type ThemeId =
  | 'kashi-light'
  | 'kashi-dark'
  | 'kavir-light'
  | 'kavir-dark'
  | 'anar-light'
  | 'anar-dark'
  | 'goy-light'
  | 'goy-dark';

export type ThemeTokens = {
  bg: string;
  surface: string;
  text: string;
  textMuted: string;
  separator: string;
  border: string;
  accent: string;
  onAccent: string;
  selected: string;
  focus: string;
  stateTodo: string;
  stateDoing: string;
  stateDone: string;
  blocked: string;
  danger: string;
};

export type ThemeInfo = {
  id: ThemeId;
  key: string;
  name: string;
  family: string;
  isDark: boolean;
  tokens: ThemeTokens;
};

function mix(hex1: string, hex2: string, t: number): string {
  const h1 = hex1.replace('#', '');
  const h2 = hex2.replace('#', '');
  const c1 = [
    parseInt(h1.slice(0, 2), 16),
    parseInt(h1.slice(2, 4), 16),
    parseInt(h1.slice(4, 6), 16),
  ];
  const c2 = [
    parseInt(h2.slice(0, 2), 16),
    parseInt(h2.slice(2, 4), 16),
    parseInt(h2.slice(4, 6), 16),
  ];
  const out = c1.map((c, i) => Math.round(c + (c2[i] - c) * t));
  return `#${out.map((v) => v.toString(16).padStart(2, '0')).join('')}`;
}

function base(
  bgCanvas: string,
  bgSurface: string,
  inkPrimary: string,
  inkMuted: string,
  accent: string,
  accentInk: string,
  statusDone: string,
  statusProgress: string,
  statusDanger: string,
  isDark: boolean,
): ThemeTokens {
  const edge = isDark ? '#ffffff' : '#000000';
  return {
    bg: bgCanvas,
    surface: bgSurface,
    text: inkPrimary,
    textMuted: inkMuted,
    separator: mix(bgCanvas, edge, isDark ? 0.11 : 0.08),
    border: mix(bgCanvas, edge, isDark ? 0.22 : 0.16),
    accent,
    onAccent: accentInk,
    selected: mix(bgCanvas, accent, isDark ? 0.18 : 0.10),
    focus: accent,
    stateTodo: inkMuted,
    stateDoing: statusProgress,
    stateDone: statusDone,
    blocked: statusProgress,
    danger: statusDanger,
  };
}

export const THEMES: ThemeInfo[] = [
  {
    id: 'kashi-light',
    key: 'kashi-light',
    name: 'Kashi Light',
    family: 'Kashi',
    isDark: false,
    tokens: base('#eef2f7', '#f8fafc', '#1a2430', '#54667d', '#245a8e', '#ffffff', '#276844', '#855317', '#a3313a', false),
  },
  {
    id: 'kashi-dark',
    key: 'kashi-dark',
    name: 'Kashi Dark',
    family: 'Kashi',
    isDark: true,
    tokens: base('#141920', '#1d2430', '#e2e7ec', '#8a9bb0', '#7eb0dc', '#141920', '#81b78e', '#d29b52', '#dc7a7a', true),
  },
  {
    id: 'kavir-light',
    key: 'kavir-light',
    name: 'Kavir Light',
    family: 'Kavir',
    isDark: false,
    tokens: base('#f5efe6', '#fbf7f1', '#2e2922', '#6b5f50', '#23696b', '#fbf7f1', '#2e673e', '#875415', '#a3362c', false),
  },
  {
    id: 'kavir-dark',
    key: 'kavir-dark',
    name: 'Kavir Dark',
    family: 'Kavir',
    isDark: true,
    tokens: base('#1a1814', '#26231f', '#eae3d9', '#9e907e', '#89b6b2', '#1a1814', '#87b585', '#d59a4e', '#dc7a7a', true),
  },
  {
    id: 'anar-light',
    key: 'anar-light',
    name: 'Anar Light',
    family: 'Anar',
    isDark: false,
    tokens: base('#f6eeef', '#fcf8f8', '#2e2027', '#745e65', '#8f3f5b', '#ffffff', '#2b6941', '#a06a1c', '#a3313a', false),
  },
  {
    id: 'anar-dark',
    key: 'anar-dark',
    name: 'Anar Dark',
    family: 'Anar',
    isDark: true,
    tokens: base('#1c1418', '#261c22', '#ece2e3', '#9d8489', '#d28b9d', '#1c1418', '#81b78e', '#d29b52', '#dc7a7a', true),
  },
  {
    id: 'goy-light',
    key: 'goy-light',
    name: 'Goy Light',
    family: 'Goy',
    isDark: false,
    tokens: base('#f1f6f5', '#f8fbfa', '#1e2d2f', '#5b7372', '#1b6e73', '#f8fbfa', '#266b3e', '#8c5214', '#a62c38', false),
  },
  {
    id: 'goy-dark',
    key: 'goy-dark',
    name: 'Goy Dark',
    family: 'Goy',
    isDark: true,
    tokens: base('#141c1d', '#1d282a', '#dce7e5', '#7e9895', '#8fd3c8', '#141c1d', '#82b889', '#d99b52', '#e07a78', true),
  },
];

const THEME_ALIASES: Record<string, ThemeId> = {
  KashiLight: 'kashi-light',
  KashiDark: 'kashi-dark',
  KavirLight: 'kavir-light',
  KavirDark: 'kavir-dark',
  AnarLight: 'anar-light',
  AnarDark: 'anar-dark',
  GoyLight: 'goy-light',
  GoyDark: 'goy-dark',
};

export function getTheme(id: string): ThemeInfo {
  const normalized = THEME_ALIASES[id] ?? id;
  return THEMES.find((t) => t.id === normalized) ?? THEMES[0];
}

export const DEFAULT_THEME: ThemeId = 'kashi-light';

export const FONT = {
  regular: 'IBMPlexSans-Regular',
  medium: 'IBMPlexSans-Medium',
  semibold: 'IBMPlexSans-SemiBold',
  bold: 'IBMPlexSans-Bold',
  arabicRegular: 'IBMPlexSansArabic-Regular',
  arabicMedium: 'IBMPlexSansArabic-Medium',
  arabicSemiBold: 'IBMPlexSansArabic-SemiBold',
  arabicBold: 'IBMPlexSansArabic-Bold',
  mono: 'IBMPlexMono-Regular',
  monoMedium: 'IBMPlexMono-Medium',
} as const;

export function plexFont(
  weight: 'regular' | 'medium' | 'semibold' | 'bold' = 'regular',
  isRtl = false,
): string {
  if (isRtl) {
    if (weight === 'bold') return FONT.arabicBold;
    if (weight === 'semibold') return FONT.arabicSemiBold;
    if (weight === 'medium') return FONT.arabicMedium;
    return FONT.arabicRegular;
  }
  if (weight === 'bold') return FONT.bold;
  if (weight === 'semibold') return FONT.semibold;
  if (weight === 'medium') return FONT.medium;
  return FONT.regular;
}

// DESIGN-TOKENS spacing (dp) and shape constants.
export const SPACE = {
  xs: 4,
  sm: 8,
  md: 12,
  lg: 16,
  xl: 24,
  xxl: 32,
} as const;

export const RADIUS = {
  sm: 8, // inputs, buttons, nodes
  md: 12, // cards, bars, pills
  lg: 20, // sheet top corners
  row: 10, // rows
} as const;

export const BORDER = {
  hairline: 1, // separator lines
  control: 1, // subtle control outlines
  selection: 2, // selection / focus
} as const;

export const TOUCH_TARGET = 48; // dp minimum touch target
