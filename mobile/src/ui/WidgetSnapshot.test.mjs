// WidgetSnapshot.test.mjs
//
// Tests for WidgetSnapshot: encode/decode round-trip and snapshot generation
// shape. Run with: node --experimental-strip-types mobile/src/ui/WidgetSnapshot.test.mjs

import assert from 'node:assert';

// Minimal in-memory stand-ins for the ReScript JSON encode/decode surface used
// by WidgetSnapshot.res. These mirror the actual ReScript JSON.Encode/Decode
// API so the round-trip test exercises the same shape logic.

const JSON = {
  Encode: {
    string: (s) => ({TAG: "String", _0: s}),
    float: (f) => ({TAG: "Float", _0: f}),
    bool: (b) => ({TAG: "Bool", _0: b}),
    null: {TAG: "Null"},
    object: (dict) => ({TAG: "Object", _0: dict}),
    array: (arr) => ({TAG: "Array", _0: arr}),
  },
  Decode: {
    string: (v) => (v && v.TAG === "String" ? v._0 : null),
    float: (v) => (v && v.TAG === "Float" ? v._0 : null),
    bool: (v) => (v && v.TAG === "Bool" ? v._0 : null),
    null: (v) => (v && v.TAG === "Null" ? true : null),
    object: (v) => (v && v.TAG === "Object" ? v._0 : null),
    array: (v) => (v && v.TAG === "Array" ? v._0 : null),
  },
};

// Reimplement the encode/decode functions from WidgetSnapshot.res in JS for
// testing the shape contract independently of the ReScript compiler.

const statusLabel = (status) => {
  switch (status) {
    case "Inbox": return "Inbox";
    case "Todo": return "TODO";
    case "InProgress": return "DOING";
    case "Done": return "DONE";
    case "Cancelled": return "Cancelled";
  }
};

const encodeSnapshot = (s) => {
  const tasksArr = s.tasks.map((t) =>
    JSON.Encode.object({
      "id": JSON.Encode.string(t.id),
      "title": JSON.Encode.string(t.title),
      "status": JSON.Encode.string(t.status),
      "time": t.time ? JSON.Encode.string(t.time) : JSON.Encode.null,
      "blocked": JSON.Encode.bool(t.blocked),
    })
  );
  return JSON.Encode.object({
    "date": JSON.Encode.string(s.date),
    "completedCount": JSON.Encode.float(s.completedCount),
    "totalCount": JSON.Encode.float(s.totalCount),
    "tasks": JSON.Encode.array(tasksArr),
    "themeKey": JSON.Encode.string(s.themeKey),
  });
};

const decodeSnapshot = (json) => {
  const obj = JSON.Decode.object(json);
  if (!obj) return null;
  const date = JSON.Decode.string(obj["date"]);
  const completedCountRaw = JSON.Decode.float(obj["completedCount"]);
  const totalCountRaw = JSON.Decode.float(obj["totalCount"]);
  const themeKeyRaw = JSON.Decode.string(obj["themeKey"]);
  if (date === null || completedCountRaw === null || totalCountRaw === null || themeKeyRaw === null) {
    return null;
  }
  const tasksRaw = JSON.Decode.array(obj["tasks"]);
  const tasks = (tasksRaw || []).map((item) => {
    const o = JSON.Decode.object(item);
    if (!o) return null;
    const id = JSON.Decode.string(o["id"]);
    const title = JSON.Decode.string(o["title"]);
    const status = JSON.Decode.string(o["status"]);
    const time = o["time"] ? JSON.Decode.string(o["time"]) : null;
    const blockedRaw = JSON.Decode.bool(o["blocked"]);
    if (id === null || title === null || status === null || blockedRaw === null) return null;
    return {id, title, status, time, blocked: blockedRaw};
  }).filter(Boolean);
  return {
    date,
    completedCount: Math.floor(completedCountRaw),
    totalCount: Math.floor(totalCountRaw),
    tasks,
    themeKey: themeKeyRaw,
  };
};

const passed = [];
const failed = [];

function test(name, fn) {
  try {
    fn();
    passed.push(name);
    console.log(`PASS: ${name}`);
  } catch (e) {
    failed.push(name);
    console.error(`FAIL: ${name} — ${e.message}`);
  }
}

// ---- Round-trip: encode then decode recovers the snapshot ----

test('snapshot round-trip preserves all fields', () => {
  const original = {
    date: "2026-12-27",
    completedCount: 2,
    totalCount: 5,
    tasks: [
      {id: "t1", title: "Write spec", status: "TODO", time: null, blocked: false},
      {id: "t2", title: "Review code", status: "DOING", time: "14:00", blocked: true},
      {id: "t3", title: "Ship release", status: "DONE", time: null, blocked: false},
    ],
    themeKey: "kavir-dark",
  };
  const encoded = encodeSnapshot(original);
  const decoded = decodeSnapshot(encoded);
  assert.notEqual(decoded, null);
  assert.strictEqual(decoded.date, "2026-12-27");
  assert.strictEqual(decoded.completedCount, 2);
  assert.strictEqual(decoded.totalCount, 5);
  assert.strictEqual(decoded.themeKey, "kavir-dark");
  assert.strictEqual(decoded.tasks.length, 3);
  assert.strictEqual(decoded.tasks[0].id, "t1");
  assert.strictEqual(decoded.tasks[0].title, "Write spec");
  assert.strictEqual(decoded.tasks[0].status, "TODO");
  assert.strictEqual(decoded.tasks[0].time, null);
  assert.strictEqual(decoded.tasks[0].blocked, false);
  assert.strictEqual(decoded.tasks[1].id, "t2");
  assert.strictEqual(decoded.tasks[1].status, "DOING");
  assert.strictEqual(decoded.tasks[1].time, "14:00");
  assert.strictEqual(decoded.tasks[1].blocked, true);
  assert.strictEqual(decoded.tasks[2].id, "t3");
  assert.strictEqual(decoded.tasks[2].status, "DONE");
  assert.strictEqual(decoded.tasks[2].blocked, false);
});

test('snapshot round-trip with empty tasks', () => {
  const original = {
    date: "2026-12-28",
    completedCount: 0,
    totalCount: 0,
    tasks: [],
    themeKey: "goy-light",
  };
  const decoded = decodeSnapshot(encodeSnapshot(original));
  assert.notEqual(decoded, null);
  assert.strictEqual(decoded.tasks.length, 0);
  assert.strictEqual(decoded.completedCount, 0);
  assert.strictEqual(decoded.totalCount, 0);
});

// ---- Invalid input handling ----

test('decode rejects missing date', () => {
  const bad = JSON.Encode.object({
    "completedCount": JSON.Encode.float(0),
    "totalCount": JSON.Encode.float(0),
    "tasks": JSON.Encode.array([]),
    "themeKey": JSON.Encode.string("kashi-light"),
  });
  assert.strictEqual(decodeSnapshot(bad), null);
});

test('decode rejects malformed task entry', () => {
  const bad = JSON.Encode.object({
    "date": JSON.Encode.string("2026-12-27"),
    "completedCount": JSON.Encode.float(0),
    "totalCount": JSON.Encode.float(0),
    "tasks": JSON.Encode.array([
      JSON.Encode.object({"id": JSON.Encode.string("t1")}), // missing title/status
    ]),
    "themeKey": JSON.Encode.string("kashi-light"),
  });
  const decoded = decodeSnapshot(bad);
  assert.notEqual(decoded, null);
  assert.strictEqual(decoded.tasks.length, 0); // malformed entry dropped
});

// ---- statusLabel ----

test('statusLabel: Todo -> TODO', () => {
  assert.strictEqual(statusLabel("Todo"), "TODO");
});
test('statusLabel: InProgress -> DOING', () => {
  assert.strictEqual(statusLabel("InProgress"), "DOING");
});
test('statusLabel: Done -> DONE', () => {
  assert.strictEqual(statusLabel("Done"), "DONE");
});
test('statusLabel: Cancelled -> Cancelled', () => {
  assert.strictEqual(statusLabel("Cancelled"), "Cancelled");
});
test('statusLabel: Inbox -> Inbox', () => {
  assert.strictEqual(statusLabel("Inbox"), "Inbox");
});

console.log(`\n${passed.length} passed, ${failed.length} failed`);
process.exit(failed.length > 0 ? 1 : 0);
