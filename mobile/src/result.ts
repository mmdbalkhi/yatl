// mobile/src/result.ts
// Type guards for ReScript result values (compiled to .res.mjs).
// ReScript `result<a, e>` compiles to { TAG: "Ok" | "Error", _0: value }.

export type ReScriptOk<T> = { TAG: 'Ok'; _0: T };
export type ReScriptError = { TAG: 'Error'; _0: string };

export function isOk<T>(
  r: ReScriptOk<T> | ReScriptError,
): r is ReScriptOk<T> {
  return r !== null && typeof r === 'object' && r.TAG === 'Ok';
}

export function isError<T>(
  r: ReScriptOk<T> | ReScriptError,
): r is ReScriptError {
  return r !== null && typeof r === 'object' && r.TAG === 'Error';
}
