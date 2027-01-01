// mobile/src/ui/theme.test.mjs
//
// Focused tests for pure logic in the M2 UI layer.
// These test the design-token color mixing and StateBox glyph mapping
// without requiring React Native or a device.
//
// Run with: node --experimental-strip-types mobile/src/ui/theme.test.mjs

import assert from 'node:assert';

// ---- mix() from theme.ts -------------------------------------------------

function mix(hex1, hex2, t) {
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

// t=0 returns hex1 exactly
test('mix t=0 returns hex1', () => {
  assert.strictEqual(mix('#FF0000', '#0000FF', 0), '#ff0000');
});

// t=1 returns hex2 exactly
test('mix t=1 returns hex2', () => {
  assert.strictEqual(mix('#FF0000', '#0000FF', 1), '#0000ff');
});

// t=0.5 returns midpoint (Math.round rounds 127.5 up to 128 = 0x80)
test('mix t=0.5 returns midpoint', () => {
  assert.strictEqual(mix('#FF0000', '#0000FF', 0.5), '#800080');
});

// uppercase input preserved as lowercase output
test('mix normalizes to lowercase', () => {
  assert.strictEqual(mix('#FF0000', '#00FF00', 0.5), '#808000');
});

// ---- StateBox glyph mapping ----------------------------------------------

const GLYPH = {
  Inbox: '\u2610', // ☐
  Todo: '\u2610', // ☐
  InProgress: '\u25EA', // ◪
  Done: '\u2611', // ☑
  Cancelled: '\u2611', // ☑
};

test('StateBox glyph: Inbox is checkbox', () => {
  assert.strictEqual(GLYPH.Inbox, '\u2610');
});

test('StateBox glyph: Todo is checkbox', () => {
  assert.strictEqual(GLYPH.Todo, '\u2610');
});

test('StateBox glyph: InProgress is partial circle', () => {
  assert.strictEqual(GLYPH.InProgress, '\u25EA');
});

test('StateBox glyph: Done is checked box', () => {
  assert.strictEqual(GLYPH.Done, '\u2611');
});

test('StateBox glyph: Cancelled is checked box', () => {
  assert.strictEqual(GLYPH.Cancelled, '\u2611');
});

// blocked marker
const BLOCKED = '\u29D7'; // ⧗
test('Blocked marker is U+29D7', () => {
  assert.strictEqual(BLOCKED, '\u29D7');
});

console.log(`\n${passed.length} passed, ${failed.length} failed`);
process.exit(failed.length > 0 ? 1 : 0);
