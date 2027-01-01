// Settings screen — ReScript.
// Theme (8 Persian Landscapes), Mode (Light/Dark), Calendar (Jalali/Gregorian),
// Week start (Saturday/Monday/Sunday). Settings persist to SQLite via Core.

open Types
open RN
open UiShared
open Icons
open MobileTheme

let sectionTitleStyle = style(
  ~fontSize=18.0,
  ~fontWeight="600",
  ~color=cText,
  ~marginBottom=4.0,
  (),
)

let sectionSubtitleStyle = style(
  ~fontSize=13.0,
  ~color=cTextMuted,
  ~marginBottom=12.0,
  (),
)

@react.component
let make = (
  ~appState: AppState.t,
  ~onThemeChange: (id) => unit,
  ~onCalendarSystemChange: (calendarSystem) => unit,
  ~onWeekStartChange: (weekStartDay) => unit,
) => {
  let (themeId, setThemeId) = React.useState(() => defaultTheme)
  let (calendarSystem, setCalendarSystem) = React.useState(() => Gregorian)
  let (weekStart, setWeekStart) = React.useState(() => defaultWeekStartForSystem(Gregorian))

  let themeLabel = (id: id): string =>
    switch id {
    | KashiLight => "Kashi Light"
    | KashiDark => "Kashi Dark"
    | KavirLight => "Kavir Light"
    | KavirDark => "Kavir Dark"
    | AnarLight => "Anar Light"
    | AnarDark => "Anar Dark"
    | GoyLight => "Goy Light"
    | GoyDark => "Goy Dark"
    }

  let themeFamilies = [
    ("Kashi", (KashiLight, KashiDark)),
    ("Kavir", (KavirLight, KavirDark)),
    ("Anar", (AnarLight, AnarDark)),
    ("Goy", (GoyLight, GoyDark)),
  ]

  let isDark = (id: id): bool =>
    switch id {
    | KashiLight | KavirLight | AnarLight | GoyLight => false
    | KashiDark | KavirDark | AnarDark | GoyDark => true
    }

  let renderSegBtn = (label, active, onPress) =>
    <TouchableOpacity
      style={style(
        ~flex=1.0,
        ~alignItems="center",
        ~justifyContent="center",
        ~paddingVertical=10.0,
        ~backgroundColor=active ? cSelected : "transparent",
        (),
      )}
      onPress={onPress}
    >
      <Text
        style={style(
          ~fontSize=14.0,
          ~fontWeight=active ? "600" : "500",
          ~color=active ? cAccent : cTextMuted,
          (),
        )}
      >
        {React.string(label)}
      </Text>
    </TouchableOpacity>

  let renderSegGroup = (label, children) =>
    <View style={style(~marginBottom=24.0, ())}>
      <Text style=sectionTitleStyle> {React.string(label)} </Text>
      <View
        style={style(
          ~flexDirection="row",
          ~borderWidth=1.0,
          ~borderColor=cSeparator,
          ~borderRadius=4.0,
          ~overflow="hidden",
          (),
        )}
      >
        {children}
      </View>
    </View>

  let renderThemeRow = ((familyName, (light, dark))) => {
    let lightLabel = themeLabel(light)
    let darkLabel = themeLabel(dark)

    <View
      key=familyName
      style={style(
        ~flexDirection="row",
        ~alignItems="center",
        ~gap=8.0,
        ~marginBottom=8.0,
        (),
      )}
    >
      <Text style={style(~width=64.0, ~fontSize=14.0, ~color=cText, ())}>
        {React.string(familyName)}
      </Text>
      <TouchableOpacity
        style={style(
          ~flex=1.0,
          ~alignItems="center",
          ~paddingVertical=8.0,
          ~borderWidth=1.0,
          ~borderColor=themeId == light ? cAccent : cBorder,
          ~borderRadius=4.0,
          ~backgroundColor=themeId == light ? cSelected : cSurface,
          (),
        )}
        onPress={() => {
          setThemeId(_ => light)
          onThemeChange(light)
        }}
      >
        <Text
          style={style(
            ~fontSize=12.0,
            ~fontWeight=themeId == light ? "600" : "500",
            ~color=themeId == light ? cAccent : cText,
            (),
          )}
          numberOfLines=1
        >
          {React.string(lightLabel ++ (isDark(light) ? "" : " ☀"))}
        </Text>
      </TouchableOpacity>
      <TouchableOpacity
        style={style(
          ~flex=1.0,
          ~alignItems="center",
          ~paddingVertical=8.0,
          ~borderWidth=1.0,
          ~borderColor=themeId == dark ? cAccent : cBorder,
          ~borderRadius=4.0,
          ~backgroundColor=themeId == dark ? cSelected : cSurface,
          (),
        )}
        onPress={() => {
          setThemeId(_ => dark)
          onThemeChange(dark)
        }}
      >
        <Text
          style={style(
            ~fontSize=12.0,
            ~fontWeight=themeId == dark ? "600" : "500",
            ~color=themeId == dark ? cAccent : cText,
            (),
          )}
          numberOfLines=1
        >
          {React.string(darkLabel ++ (isDark(dark) ? " 🌙" : ""))}
        </Text>
      </TouchableOpacity>
    </View>
  }

  <View style={style(~backgroundColor=cBg, ~padding=16.0, ())}>
    <View style={style(~marginBottom=24.0, ())}>
      <Text style=sectionTitleStyle> {React.string("Theme")} </Text>
      <Text style=sectionSubtitleStyle>
        {React.string("Persian Landscapes — eight modus-themes palettes.")}
      </Text>
      {themeFamilies->Array.map(renderThemeRow)->React.array}
    </View>

    {renderSegGroup(
      "Mode",
      <>
        {renderSegBtn("Light", isDark(themeId) == false, () => {
          let next = switch themeId {
          | KashiLight => KashiLight
          | KashiDark => KashiLight
          | KavirLight => KavirLight
          | KavirDark => KavirLight
          | AnarLight => AnarLight
          | AnarDark => AnarLight
          | GoyLight => GoyLight
          | GoyDark => GoyLight
          }
          setThemeId(_ => next)
          onThemeChange(next)
        })}
        {renderSegBtn("Dark", isDark(themeId) == true, () => {
          let next = switch themeId {
          | KashiLight => KashiDark
          | KashiDark => KashiDark
          | KavirLight => KavirDark
          | KavirDark => KavirDark
          | AnarLight => AnarDark
          | AnarDark => AnarDark
          | GoyLight => GoyDark
          | GoyDark => GoyDark
          }
          setThemeId(_ => next)
          onThemeChange(next)
        })}
      </>,
    )}

    {renderSegGroup(
      "Calendar",
      <>
        {renderSegBtn("Gregorian", calendarSystem == Gregorian, () => {
          setCalendarSystem(_ => Gregorian)
          setWeekStart(_ => defaultWeekStartForSystem(Gregorian))
          onCalendarSystemChange(Gregorian)
        })}
        {renderSegBtn("Jalali", calendarSystem == Jalali, () => {
          setCalendarSystem(_ => Jalali)
          setWeekStart(_ => defaultWeekStartForSystem(Jalali))
          onCalendarSystemChange(Jalali)
        })}
      </>,
    )}

    {renderSegGroup(
      "Week start",
      <>
        {renderSegBtn("Saturday", weekStart == Saturday, () => {
          setWeekStart(_ => Saturday)
          onWeekStartChange(Saturday)
        })}
        {renderSegBtn("Monday", weekStart == Monday, () => {
          setWeekStart(_ => Monday)
          onWeekStartChange(Monday)
        })}
        {renderSegBtn("Sunday", weekStart == Sunday, () => {
          setWeekStart(_ => Sunday)
          onWeekStartChange(Sunday)
        })}
      </>,
    )}
  </View>
}
