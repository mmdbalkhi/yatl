// React Native component bindings for ReScript JSX.

type style

// Light "Kashi" palette (kept consistent with Icons.res).
let cBg = "#FBFDFF"
let cSurface = "#FFFFFF"
let cText = "#1A2430"
let cTextMuted = "#64748B"
let cSeparator = "#E2E8F0"
let cBorder = "#CBD5E1"
let cAccent = "#1F527A"
let cOnAccent = "#FFFFFF"
let cSelected = "#EAF2FA"
let cDanger = "#B91C1C"
let cBlocked = "#B45309"
let cDone = "#15803D"

@obj
external style: (
  ~flex: float=?,
  ~flexGrow: float=?,
  ~flexShrink: float=?,
  ~flexDirection: string=?,
  ~alignItems: string=?,
  ~alignSelf: string=?,
  ~justifyContent: string=?,
  ~flexWrap: string=?,
  ~gap: float=?,
  ~padding: float=?,
  ~paddingHorizontal: float=?,
  ~paddingVertical: float=?,
  ~paddingTop: float=?,
  ~paddingBottom: float=?,
  ~paddingLeft: float=?,
  ~paddingRight: float=?,
  ~margin: float=?,
  ~marginHorizontal: float=?,
  ~marginVertical: float=?,
  ~marginBottom: float=?,
  ~marginTop: float=?,
  ~marginRight: float=?,
  ~marginLeft: float=?,
  ~width: float=?,
  ~height: float=?,
  ~minWidth: float=?,
  ~minHeight: float=?,
  ~maxWidth: float=?,
  ~maxHeight: float=?,
  ~position: string=?,
  ~top: float=?,
  ~bottom: float=?,
  ~left: float=?,
  ~right: float=?,
  ~borderRadius: float=?,
  ~borderTopLeftRadius: float=?,
  ~borderTopRightRadius: float=?,
  ~borderWidth: float=?,
  ~borderTopWidth: float=?,
  ~borderBottomWidth: float=?,
  ~borderLeftWidth: float=?,
  ~borderRightWidth: float=?,
  ~borderColor: string=?,
  ~borderTopColor: string=?,
  ~borderBottomColor: string=?,
  ~borderLeftColor: string=?,
  ~borderRightColor: string=?,
  ~borderStyle: string=?,
  ~backgroundColor: string=?,
  ~color: string=?,
  ~fontSize: float=?,
  ~fontWeight: string=?,
  ~fontFamily: string=?,
  ~lineHeight: float=?,
  ~textAlign: string=?,
  ~textAlignVertical: string=?,
  ~opacity: float=?,
  ~overflow: string=?,
  ~zIndex: float=?,
  unit,
) => style = ""

// Dynamic active theme palette — updated by App.tsx whenever the user picks a theme.
// All ReScript mobile views reference the canonical Kashi Light hex tokens above;
// RN primitives remap those tokens on render so every screen re-themes cleanly.
let setThemeTokens: JSON.t => unit = %raw(`(function () {
  var active = {
    bg: "#EEF2F7",
    surface: "#F8FAFC",
    text: "#1A2430",
    textMuted: "#54667D",
    separator: "#DCE3EC",
    border: "#C8D3E0",
    accent: "#245A8E",
    onAccent: "#FFFFFF",
    selected: "#DDE9F4",
    stateDone: "#276844",
    blocked: "#855317",
    danger: "#A3313A",
  };
  globalThis.__yatlThemeTokens = active;
  return function setThemeTokens(t) {
    if (t && typeof t === "object") {
      globalThis.__yatlThemeTokens = Object.assign({}, active, t);
    }
  };
})()`)

let resolveColor: (option<string>, string) => option<string> = %raw(`function (val, prop) {
  if (typeof val !== "string" || val[0] !== "#") return val;
  var t = globalThis.__yatlThemeTokens;
  if (!t) return val;
  switch (val.toUpperCase()) {
    case "#FBFDFF": return t.bg;
    case "#FFFFFF": return prop === "color" ? t.onAccent : t.surface;
    case "#1A2430": return t.text;
    case "#64748B": return t.textMuted;
    case "#E2E8F0": return t.separator;
    case "#CBD5E1": return t.border;
    case "#1F527A": return t.accent;
    case "#EAF2FA":
    case "#DBEAFE": return t.selected;
    case "#B91C1C": return t.danger;
    case "#B45309": return t.blocked;
    case "#15803D": return t.stateDone;
    default: return val;
  }
}`)

let resolveThemeStyle: option<style> => option<style> = %raw(`function (st) {
  if (!st || typeof st !== "object") return st;
  var t = globalThis.__yatlThemeTokens;
  if (!t) return st;
  var keys = [
    "backgroundColor",
    "color",
    "borderColor",
    "borderTopColor",
    "borderBottomColor",
    "borderLeftColor",
    "borderRightColor",
  ];
  var out = Object.assign({}, st);
  for (var i = 0; i < keys.length; i++) {
    var k = keys[i];
    var v = out[k];
    if (typeof v === "string" && v[0] === "#") {
      switch (v.toUpperCase()) {
        case "#FBFDFF": out[k] = t.bg; break;
        case "#FFFFFF": out[k] = k === "color" ? t.onAccent : t.surface; break;
        case "#1A2430": out[k] = t.text; break;
        case "#64748B": out[k] = t.textMuted; break;
        case "#E2E8F0": out[k] = t.separator; break;
        case "#CBD5E1": out[k] = t.border; break;
        case "#1F527A": out[k] = t.accent; break;
        case "#EAF2FA":
        case "#DBEAFE": out[k] = t.selected; break;
        case "#B91C1C": out[k] = t.danger; break;
        case "#B45309": out[k] = t.blocked; break;
        case "#15803D": out[k] = t.stateDone; break;
      }
    }
  }
  return out;
}`)

module RawView = {
  @module("react-native") @react.component
  external make: (
    ~children: React.element=?,
    ~style: style=?,
    ~accessibilityLabel: string=?,
    unit,
  ) => React.element = "View"
}

module View = {
  @react.component
  let make = (
    ~children: option<React.element>=?,
    ~style: option<style>=?,
    ~accessibilityLabel: option<string>=?,
  ) => {
    let resolved = resolveThemeStyle(style)
    <RawView style=?resolved ?accessibilityLabel>
      {children->Option.getOr(React.null)}
    </RawView>
  }
}

// Automatically maps theme tokens + fontWeight + RTL script to bundled IBM Plex Sans / Arabic TTFs
// so Android never falls back to Roboto when fontWeight is specified.
let applyPlexStyle: (option<style>, option<React.element>) => style = %raw(`function (st, children) {
  const flat = Object.assign({}, st || {});
  var t = globalThis.__yatlThemeTokens;
  if (t) {
    var keys = ["backgroundColor", "color", "borderColor", "borderTopColor", "borderBottomColor", "borderLeftColor", "borderRightColor"];
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      var v = flat[k];
      if (typeof v === "string" && v[0] === "#") {
        switch (v.toUpperCase()) {
          case "#FBFDFF": flat[k] = t.bg; break;
          case "#FFFFFF": flat[k] = k === "color" ? t.onAccent : t.surface; break;
          case "#1A2430": flat[k] = t.text; break;
          case "#64748B": flat[k] = t.textMuted; break;
          case "#E2E8F0": flat[k] = t.separator; break;
          case "#CBD5E1": flat[k] = t.border; break;
          case "#1F527A": flat[k] = t.accent; break;
          case "#EAF2FA":
          case "#DBEAFE": flat[k] = t.selected; break;
          case "#B91C1C": flat[k] = t.danger; break;
          case "#B45309": flat[k] = t.blocked; break;
          case "#15803D": flat[k] = t.stateDone; break;
        }
      }
    }
  }
  if (!flat.fontFamily) {
    let text = "";
    if (typeof children === "string") text = children;
    else if (Array.isArray(children)) text = children.filter(c => typeof c === "string").join("");
    const isRtl = /[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]/.test(text);
    const w = String(flat.fontWeight || "400");
    const prefix = isRtl ? "IBMPlexSansArabic" : "IBMPlexSans";
    if (w === "700" || w === "800" || w === "900" || w === "bold") {
      flat.fontFamily = prefix + "-Bold";
    } else if (w === "600") {
      flat.fontFamily = prefix + "-SemiBold";
    } else if (w === "500") {
      flat.fontFamily = prefix + "-Medium";
    } else {
      flat.fontFamily = prefix + "-Regular";
    }
    delete flat.fontWeight;
  }
  return flat;
}`)

module RawText = {
  @module("react-native") @react.component
  external make: (
    ~children: React.element=?,
    ~style: style=?,
    ~numberOfLines: int=?,
    ~accessibilityLabel: string=?,
    unit,
  ) => React.element = "Text"
}

module Text = {
  @react.component
  let make = (
    ~children: option<React.element>=?,
    ~style: option<style>=?,
    ~numberOfLines: option<int>=?,
    ~accessibilityLabel: option<string>=?,
  ) => {
    let resolved = applyPlexStyle(style, children)
    <RawText style=resolved ?numberOfLines ?accessibilityLabel>
      {children->Option.getOr(React.null)}
    </RawText>
  }
}

module RawTextInput = {
  @module("react-native") @react.component
  external make: (
    ~style: style=?,
    ~value: string,
    ~placeholder: string=?,
    ~placeholderTextColor: string=?,
    ~onChangeText: string => unit,
    ~onBlur: unit => unit=?,
    ~onSubmitEditing: unit => unit=?,
    ~editable: bool=?,
    ~multiline: bool=?,
    ~autoFocus: bool=?,
    ~returnKeyType: string=?,
    unit,
  ) => React.element = "TextInput"
}

module TextInput = {
  @react.component
  let make = (
    ~style: option<style>=?,
    ~value: string,
    ~placeholder: option<string>=?,
    ~placeholderTextColor: option<string>=?,
    ~onChangeText: string => unit,
    ~onBlur: option<unit => unit>=?,
    ~onSubmitEditing: option<unit => unit>=?,
    ~editable: option<bool>=?,
    ~multiline: option<bool>=?,
    ~autoFocus: option<bool>=?,
    ~returnKeyType: option<string>=?,
  ) => {
    let resolved = applyPlexStyle(style, Some(React.string(value)))
    let resolvedPlaceholder = resolveColor(placeholderTextColor, "color")
    <RawTextInput
      style=resolved
      value
      ?placeholder
      placeholderTextColor=?resolvedPlaceholder
      onChangeText
      ?onBlur
      ?onSubmitEditing
      ?editable
      ?multiline
      ?autoFocus
      ?returnKeyType
    />
  }
}

module RawTouchableOpacity = {
  @module("react-native") @react.component
  external make: (
    ~children: React.element=?,
    ~style: style=?,
    ~onPress: unit => unit=?,
    ~onLongPress: unit => unit=?,
    ~disabled: bool=?,
    ~activeOpacity: float=?,
    ~accessibilityLabel: string=?,
    unit,
  ) => React.element = "TouchableOpacity"
}

module TouchableOpacity = {
  @react.component
  let make = (
    ~children: option<React.element>=?,
    ~style: option<style>=?,
    ~onPress: option<unit => unit>=?,
    ~onLongPress: option<unit => unit>=?,
    ~disabled: option<bool>=?,
    ~activeOpacity: option<float>=?,
    ~accessibilityLabel: option<string>=?,
  ) => {
    let resolved = resolveThemeStyle(style)
    <RawTouchableOpacity
      style=?resolved ?onPress ?onLongPress ?disabled ?activeOpacity ?accessibilityLabel
    >
      {children->Option.getOr(React.null)}
    </RawTouchableOpacity>
  }
}

module RawScrollView = {
  @module("react-native") @react.component
  external make: (
    ~children: React.element=?,
    ~style: style=?,
    ~contentContainerStyle: style=?,
    ~horizontal: bool=?,
    ~showsHorizontalScrollIndicator: bool=?,
    ~showsVerticalScrollIndicator: bool=?,
    ~keyboardShouldPersistTaps: string=?,
    ~nestedScrollEnabled: bool=?,
    unit,
  ) => React.element = "ScrollView"
}

module ScrollView = {
  @react.component
  let make = (
    ~children: option<React.element>=?,
    ~style: option<style>=?,
    ~contentContainerStyle: option<style>=?,
    ~horizontal: option<bool>=?,
    ~showsHorizontalScrollIndicator: option<bool>=?,
    ~showsVerticalScrollIndicator: option<bool>=?,
    ~keyboardShouldPersistTaps: option<string>=?,
    ~nestedScrollEnabled: option<bool>=?,
  ) => {
    let resolvedStyle = resolveThemeStyle(style)
    let resolvedContent = resolveThemeStyle(contentContainerStyle)
    <RawScrollView
      style=?resolvedStyle
      contentContainerStyle=?resolvedContent
      ?horizontal
      ?showsHorizontalScrollIndicator
      ?showsVerticalScrollIndicator
      ?keyboardShouldPersistTaps
      ?nestedScrollEnabled
    >
      {children->Option.getOr(React.null)}
    </RawScrollView>
  }
}

module Modal = {
  @module("react-native") @react.component
  external make: (
    ~children: React.element=?,
    ~visible: bool=?,
    ~transparent: bool=?,
    ~animationType: string=?,
    ~onRequestClose: unit => unit=?,
    unit,
  ) => React.element = "Modal"
}
