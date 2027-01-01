// mobile/src/declarations.d.ts
// Ambient declarations for compiled ReScript modules (.res.mjs).
// These are produced by the ReScript compiler and are not TypeScript;
// treat them as untyped so tsc does not attempt to parse them.
// The Core import in App.tsx is already annotated `@ts-ignore`.

declare module './src/MobileShell.res.mjs' {
  const _: any;
  export = _;
}

declare module './src/adapters/SQLiteBridge.res.mjs' {
  const _: any;
  export = _;
}

declare module './MobileCalendarView.res.mjs' {
  const _: any;
  export default _;
}

declare module './TaskListView.res.mjs' {
  const _: any;
  export default _;
}

declare module './TaskDetailsView.res.mjs' {
  const _: any;
  export default _;
}

declare module './MobileTaskDagView.res.mjs' {
  const _: any;
  export default _;
}

declare module './Icons.res.mjs' {
  const _: any;
  export default _;
}

declare module './UiShared.res.mjs' {
  const _: any;
  export default _;
}

declare module './MobileTheme.res.mjs' {
  const _: any;
  export default _;
}
