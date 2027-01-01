// Minimal browser FFI boundary (timestamps, local today date, UUID generation, clipboard/download).

@val external nowMs: unit => float = "Date.now"

let localToday = (): Types.dateOnly => DateOnly.fromLocalTimestamp(nowMs())

let generateId: unit => string = %raw(`function () {
  if (typeof globalThis !== 'undefined' && globalThis.crypto && typeof globalThis.crypto.randomUUID === 'function') {
    return globalThis.crypto.randomUUID();
  }
  const buf = globalThis.crypto.getRandomValues(new Uint8Array(16));
  buf[6] = (buf[6] & 0x0f) | 0x40;
  buf[8] = (buf[8] & 0x3f) | 0x80;
  const h = [];
  for (let i = 0; i < 16; i++) {
    h.push(buf[i].toString(16).padStart(2, '0'));
  }
  return (
    h[0] + h[1] + h[2] + h[3] + '-' +
    h[4] + h[5] + '-' +
    h[6] + h[7] + '-' +
    h[8] + h[9] + '-' +
    h[10] + h[11] + h[12] + h[13] + h[14] + h[15]
  );
}`)


let downloadText: (string, string, string) => unit = %raw(`function (filename, mimeType, content) {
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(url);
}`)

let downloadJson = (filename: string, content: string): unit =>
  downloadText(filename, "application/json", content)

let notificationPermission: unit => string = %raw(`function () {
  if (typeof window === 'undefined' || typeof Notification === 'undefined') return 'unsupported';
  return Notification.permission || 'default';
}`)

let requestNotificationPermission: unit => promise<string> = %raw(`function () {
  if (typeof window === 'undefined' || typeof Notification === 'undefined') {
    return Promise.resolve('unsupported');
  }
  if (typeof Notification.requestPermission !== 'function') {
    return Promise.resolve(Notification.permission || 'default');
  }
  return Notification.requestPermission();
}`)

let notifyUser: (string, string) => unit = %raw(`function (title, body) {
  if (typeof window === 'undefined' || typeof Notification === 'undefined') return;
  if (Notification.permission === 'granted') {
    try { new Notification(title, { body: body }); } catch (_e) {}
  }
}`)

let getStoredTheme: unit => option<string> = %raw(`function () {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return undefined;
    const v = window.localStorage.getItem('yatl-theme');
    return typeof v === 'string' && v.length > 0 ? v : undefined;
  } catch (_e) {
    return undefined;
  }
}`)

let applyTheme: (string, bool) => unit = %raw(`function (themeKey, isDark) {
  try {
    if (typeof document !== 'undefined' && document.documentElement) {
      document.documentElement.setAttribute('data-theme', themeKey);
      document.documentElement.style.colorScheme = isDark ? 'dark' : 'light';
    }
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem('yatl-theme', themeKey);
    }
  } catch (_e) {}
}`)

let getStoredCalendarSystem: unit => option<string> = %raw(`function () {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return undefined;
    const v = window.localStorage.getItem('yatl-calendar');
    return typeof v === 'string' && v.length > 0 ? v : undefined;
  } catch (_e) {
    return undefined;
  }
}`)

let setStoredCalendarSystem: string => unit = %raw(`function (systemKey) {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem('yatl-calendar', systemKey);
    }
  } catch (_e) {}
}`)

let getChimeEnabled: unit => bool = %raw(`function () {
  try {
    if (typeof window === 'undefined' || !window.localStorage) return true;
    const v = window.localStorage.getItem('yatl-chime');
    if (v === 'false' || v === '0') return false;
    return true;
  } catch (_e) {
    return true;
  }
}`)

let setChimeEnabled: bool => unit = %raw(`function (enabled) {
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      window.localStorage.setItem('yatl-chime', enabled ? 'true' : 'false');
    }
  } catch (_e) {}
}`)

let playTimerChime: unit => unit = %raw(`function () {
  try {
    if (typeof window === 'undefined') return;
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return;
    const ctx = new Ctx();
    const now = ctx.currentTime;
    const notes = [523.25, 659.25];
    notes.forEach(function (freq, i) {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq, now + i * 0.16);
      gain.gain.setValueAtTime(0.0001, now + i * 0.16);
      gain.gain.exponentialRampToValueAtTime(0.14, now + i * 0.16 + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + i * 0.16 + 0.52);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now + i * 0.16);
      osc.stop(now + i * 0.16 + 0.55);
    });
    window.setTimeout(function () {
      try { ctx.close(); } catch (_e) {}
    }, 900);
  } catch (_e) {}
}`)


