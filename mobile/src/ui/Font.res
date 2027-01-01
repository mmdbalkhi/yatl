// Font loading module (DESIGN-TOKENS §8).
//
// Provides font family constants. Font loading via expo-font is deferred
// until expo-font is installed (npm install expo-font).
//
// Font files live in mobile/assets/fonts/:
//
//   IBMPlexSans-Regular.ttf
//   IBMPlexSans-Medium.ttf
//   IBMPlexSans-SemiBold.ttf
//   IBMPlexSans-Bold.ttf
//   IBMPlexSansArabic-Regular.ttf
//
// To load fonts when expo-font is available:
//   Font.loadAllFonts()  // calls expo-font's loadAsync

open MobileTheme

// Font family constants map to ReScript fontFamily variant names.
let fontFamilyName = (f: fontFamily): string => fontFamilyToString(f)

// Default font used throughout the app.
let defaultFontName = fontFamilyName(PlexSansRegular)

// Arabic font used for Arabic/Persian script text.
let arabicFontName = fontFamilyName(arabicFont)

// Loads bundled IBM Plex Sans, Arabic, and Mono TTFs via expo-font (iOS/Expo Go).
// On Android the same files are also packaged in android/app/src/main/assets/fonts/ for frame-0 native loading.
let loadAllFonts: unit => unit = %raw(`function () {
  try {
    const ExpoFont = require("expo-font");
    if (ExpoFont && typeof ExpoFont.loadAsync === "function") {
      ExpoFont.loadAsync({
        "IBMPlexSans-Regular": require("../../assets/fonts/IBMPlexSans-Regular.ttf"),
        "IBMPlexSans-Medium": require("../../assets/fonts/IBMPlexSans-Medium.ttf"),
        "IBMPlexSans-SemiBold": require("../../assets/fonts/IBMPlexSans-SemiBold.ttf"),
        "IBMPlexSans-Bold": require("../../assets/fonts/IBMPlexSans-Bold.ttf"),
        "IBMPlexSansArabic-Regular": require("../../assets/fonts/IBMPlexSansArabic-Regular.ttf"),
        "IBMPlexSansArabic-Medium": require("../../assets/fonts/IBMPlexSansArabic-Medium.ttf"),
        "IBMPlexSansArabic-SemiBold": require("../../assets/fonts/IBMPlexSansArabic-SemiBold.ttf"),
        "IBMPlexSansArabic-Bold": require("../../assets/fonts/IBMPlexSansArabic-Bold.ttf"),
        "IBMPlexMono-Regular": require("../../assets/fonts/IBMPlexMono-Regular.ttf"),
        "IBMPlexMono-Medium": require("../../assets/fonts/IBMPlexMono-Medium.ttf"),
      }).catch(function () {});
    }
  } catch (_e) {}
}`)
