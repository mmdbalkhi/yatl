// Persian Landscapes theme registry — faithful port of the eight modus-themes
// palettes by Komeil Parseh (https://github.com/mmdbalkhi/persian-landscapes).

external parseInt: string => int = "parseInt"
external floatToInt: float => int = "Math.round"

type id =
  | KashiLight
  | KashiDark
  | KavirLight
  | KavirDark
  | AnarLight
  | AnarDark
  | GoyLight
  | GoyDark

type info = {
  id: id,
  key: string,
  name: string,
  family: string,
  isDark: bool,
  description: string,
  swatchBg: string,
  swatchSurface: string,
  swatchAccent: string,
  swatchInk: string,
}

let all: array<info> = [
  {
    id: KashiLight,
    key: "kashi-light",
    name: "Kashi Light",
    family: "Kashi",
    isDark: false,
    description: "Pale stone-blue ground with cobalt and turquoise.",
    swatchBg: "#FBFDFF",
    swatchSurface: "#FFFFFF",
    swatchAccent: "#1F527A",
    swatchInk: "#1A2430",
  },
  {
    id: KashiDark,
    key: "kashi-dark",
    name: "Kashi Dark",
    family: "Kashi",
    isDark: true,
    description: "Deep lapis slate with cobalt, turquoise, and aged gold.",
    swatchBg: "#141920",
    swatchSurface: "#1C232C",
    swatchAccent: "#7EB0DC",
    swatchInk: "#E2E7EC",
  },
  {
    id: KavirLight,
    key: "kavir-light",
    name: "Kavir Light",
    family: "Kavir",
    isDark: false,
    description: "Pale sand-linen with clay, teal, and botanical green.",
    swatchBg: "#FBF9F6",
    swatchSurface: "#FFFFFF",
    swatchAccent: "#1F6A6E",
    swatchInk: "#2A241E",
  },
  {
    id: KavirDark,
    key: "kavir-dark",
    name: "Kavir Dark",
    family: "Kavir",
    isDark: true,
    description: "Warm desert stone with copper, teal, and sand-gold.",
    swatchBg: "#1A1814",
    swatchSurface: "#22201C",
    swatchAccent: "#89B6B2",
    swatchInk: "#EAE3D9",
  },
  {
    id: AnarLight,
    key: "anar-light",
    name: "Anar Light",
    family: "Anar",
    isDark: false,
    description: "Soft rose-ivory with pomegranate and mineral accents.",
    swatchBg: "#FBF7F7",
    swatchSurface: "#FFFFFF",
    swatchAccent: "#8F3F5B",
    swatchInk: "#2A2025",
  },
  {
    id: AnarDark,
    key: "anar-dark",
    name: "Anar Dark",
    family: "Anar",
    isDark: true,
    description: "Deep pomegranate with rose, pistachio, and lilac.",
    swatchBg: "#1C1418",
    swatchSurface: "#241C20",
    swatchAccent: "#D28B9D",
    swatchInk: "#ECE2E3",
  },
  {
    id: GoyLight,
    key: "goy-light",
    name: "Goy Light",
    family: "Goy",
    isDark: false,
    description: "Crisp glazed mineral light with cool botanical contrast.",
    swatchBg: "#F6FAF9",
    swatchSurface: "#FFFFFF",
    swatchAccent: "#1B6E73",
    swatchInk: "#1A282A",
  },
  {
    id: GoyDark,
    key: "goy-dark",
    name: "Goy Dark",
    family: "Goy",
    isDark: true,
    description: "Cool glazed mineral slate with turquoise and sage.",
    swatchBg: "#141C1D",
    swatchSurface: "#1C2426",
    swatchAccent: "#8FD3C8",
    swatchInk: "#DCE7E5",
  },
]

let defaultTheme: id = KashiLight

let toString = (themeId: id): string =>
  switch themeId {
  | KashiLight => "kashi-light"
  | KashiDark => "kashi-dark"
  | KavirLight => "kavir-light"
  | KavirDark => "kavir-dark"
  | AnarLight => "anar-light"
  | AnarDark => "anar-dark"
  | GoyLight => "goy-light"
  | GoyDark => "goy-dark"
  }

let fromString = (raw: string): id =>
  switch String.trim(String.toLowerCase(raw)) {
  | "kashi-light" => KashiLight
  | "kashi-dark" => KashiDark
  | "kavir-light" => KavirLight
  | "kavir-dark" => KavirDark
  | "anar-light" => AnarLight
  | "anar-dark" => AnarDark
  | "goy-light" => GoyLight
  | "goy-dark" => GoyDark
  | _ => defaultTheme
  }

let getInfo = (themeId: id): info =>
  switch all->Array.find(item => item.id == themeId) {
  | Some(item) => item
  | None => all->Array.getUnsafe(0)
  }

let isDark = (themeId: id): bool => getInfo(themeId).isDark
let label = (themeId: id): string => getInfo(themeId).name

// Semantic tokens derived from swatches, mirroring theme.ts base().
type tokens = {
  bg: string,
  surface: string,
  text: string,
  textMuted: string,
  separator: string,
  border: string,
  accent: string,
  onAccent: string,
  selected: string,
  focus: string,
  stateTodo: string,
  stateDoing: string,
  stateDone: string,
  blocked: string,
  danger: string,
}

// Mix two hex colors: `mix(a, b, t)` blends `a` `t` of the way toward `b`.
let mix = (a: string, b: string, t: float): string => {
  let h1 = String.trim(a)
  let h2 = String.trim(b)
  let (r1, g1, b1) = (String.slice(h1, ~start=1, ~end=3)->parseInt,
                      String.slice(h1, ~start=3, ~end=5)->parseInt,
                      String.slice(h1, ~start=5, ~end=7)->parseInt)
  let (r2, g2, b2) = (String.slice(h2, ~start=1, ~end=3)->parseInt,
                      String.slice(h2, ~start=3, ~end=5)->parseInt,
                      String.slice(h2, ~start=5, ~end=7)->parseInt)
  let rf1 = Int.toFloat(r1)
  let gf1 = Int.toFloat(g1)
  let bf1 = Int.toFloat(b1)
  let rf2 = Int.toFloat(r2)
  let gf2 = Int.toFloat(g2)
  let bf2 = Int.toFloat(b2)
  let round = (v: float): int => floatToInt(v +. 0.5)
  let toHex = (v: int): string => {
    let h = v->Int.toString
    String.length(h) < 2 ? "0" ++ h : h
  }
  let r = round(rf1 +. ((rf2 -. rf1) *. t))
  let g = round(gf1 +. ((gf2 -. gf1) *. t))
  let b = round(bf1 +. ((bf2 -. bf1) *. t))
  "#" ++ toHex(r) ++ toHex(g) ++ toHex(b)
}

let computeTokens = (info: info): tokens => {
  let bg = info.swatchBg
  let surface = info.swatchSurface
  let text = info.swatchInk
  let accent = info.swatchAccent
  let textMuted = mix(bg, "#000000", 0.50)
  let separator = mix(bg, "#000000", 0.08)
  let border = mix(bg, "#000000", 0.20)
  let onAccent = "#ffffff"
  let selected = mix(bg, accent, 0.07)
  let focus = accent
  let stateDone = mix(bg, "#276844", 0.5)
  let stateDoing = mix(bg, "#855317", 0.5)
  let stateTodo = textMuted
  let blocked = mix(bg, "#a3313a", 0.5)
  let danger = mix(bg, "#a3313a", 0.5)
  {
    bg, surface, text, textMuted, separator, border, accent, onAccent,
    selected, focus, stateTodo, stateDoing, stateDone, blocked, danger,
  }
}

let getTokens = (themeId: id): tokens => computeTokens(getInfo(themeId))

let families: array<(string, id, id)> = [
  ("Kashi", KashiLight, KashiDark),
  ("Kavir", KavirLight, KavirDark),
  ("Anar", AnarLight, AnarDark),
  ("Goy", GoyLight, GoyDark),
]

// Font families (DESIGN-TOKENS §8).
// Font files live in mobile/assets/fonts/ and must be loaded via expo-font
// (npm install expo-font) before use.
type fontFamily =
  | PlexSansRegular
  | PlexSansMedium
  | PlexSansSemiBold
  | PlexSansBold
  | PlexSansArabicRegular

let fontFamilyToString = (f: fontFamily): string =>
  switch f {
  | PlexSansRegular => "IBMPlexSans-Regular"
  | PlexSansMedium => "IBMPlexSans-Medium"
  | PlexSansSemiBold => "IBMPlexSans-SemiBold"
  | PlexSansBold => "IBMPlexSans-Bold"
  | PlexSansArabicRegular => "IBMPlexSansArabic-Regular"
  }

let defaultFont: fontFamily = PlexSansRegular
let arabicFont: fontFamily = PlexSansArabicRegular
