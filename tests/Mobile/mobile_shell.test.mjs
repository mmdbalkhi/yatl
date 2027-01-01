import * as MobileShell from '../../mobile/src/MobileShell.res.mjs';

function makeFakeSqliteDb() {
  const tables = new Map();
  const ensureTable = (name) => {
    if (!tables.has(name)) tables.set(name, new Map());
    return tables.get(name);
  };
  const runSql = (sql, params = []) => {
    const trimmed = sql.trim();
    let m;
    if ((m = trimmed.match(/^SELECT value FROM (\w+) WHERE key = \?$/i))) {
      const tbl = ensureTable(m[1]);
      const rows = tbl.has(params[0]) ? [{ value: tbl.get(params[0]) }] : [];
      return { rows: { length: rows.length, item: (i) => rows[i] } };
    }
    if ((m = trimmed.match(/^SELECT key, value FROM (\w+)$/i))) {
      const tbl = ensureTable(m[1]);
      const rows = Array.from(tbl.entries()).map(([key, value]) => ({ key, value }));
      return { rows: { length: rows.length, item: (i) => rows[i] } };
    }
    if ((m = trimmed.match(/^INSERT OR REPLACE INTO (\w+) \(key, value\) VALUES \(\?, \?\)$/i))) {
      ensureTable(m[1]).set(params[0], params[1]);
      return { rows: { length: 0, item: () => undefined }, rowsAffected: 1 };
    }
    if ((m = trimmed.match(/^DELETE FROM (\w+) WHERE key = \?$/i))) {
      ensureTable(m[1]).delete(params[0]);
      return { rows: { length: 0, item: () => undefined }, rowsAffected: 1 };
    }
    throw new Error(`Unsupported SQL in fake DB: ${trimmed}`);
  };
  return {
    tables,
    transaction(fn, onErr, onSuccess) {
      try {
        fn({
          executeSql(sql, params, okCb, errCb) {
            try {
              const res = runSql(sql, params);
              if (okCb) okCb(null, res);
            } catch (e) {
              if (errCb) errCb(null, e);
            }
          },
        });
        if (onSuccess) onSuccess();
      } catch (e) {
        if (onErr) onErr(e);
      }
    },
  };
}

export async function run() {
  let passed = 0;
  let failed = 0;
  const assert = (name, cond, detail = '') => {
    if (cond) {
      passed++;
      console.log(`PASS: ${name}`);
    } else {
      failed++;
      console.error(`FAIL: ${name} — ${detail}`);
    }
  };

  const fakeDb = makeFakeSqliteDb();
  const storage = { db: fakeDb };

  // 1. ensureDevice persists and reuses the same device ID across restarts
  const d1 = await MobileShell.ensureDevice(storage);
  const d2 = await MobileShell.ensureDevice(storage);
  assert(
    'MobileShell.ensureDevice reuses persisted deviceId',
    d1.TAG === 'Ok' && d2.TAG === 'Ok' && d1._0 === d2._0,
    `got ${JSON.stringify([d1, d2])}`,
  );

  // 1b. ensureDevice self-heals a corrupted pre-fix localDeviceId when operations is empty
  const badDb = makeFakeSqliteDb();
  badDb.tables.set('settings', new Map([['sync.localDeviceId', JSON.stringify({ key: 'sync.localDeviceId', value: '0=0\x810î0\n0f0¾0d0©' })]]));
  const healed = await MobileShell.ensureDevice({ db: badDb });
  assert(
    'MobileShell.ensureDevice self-heals invalid deviceId when operations is empty',
    healed.TAG === 'Ok' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(healed._0),
    JSON.stringify(healed),
  );

  // 2. createProject + createTask + logWorkSession -> replayWorkspace round-trips all entities
  const projRes = await MobileShell.createProject(storage, d1._0, 'Work', '#245a8e', 1700000000000.0);
  assert('MobileShell.createProject succeeds', projRes.TAG === 'Ok', JSON.stringify(projRes));

  const createRes = await MobileShell.createTask(
    storage,
    d1._0,
    'Mobile persistence check',
    'Notes',
    'High',
    projRes.TAG === 'Ok' ? projRes._0.id : undefined,
    { year: 2026, month: 12, day: 30 },
    1700000001000.0,
  );
  assert('MobileShell.createTask succeeds', createRes.TAG === 'Ok', JSON.stringify(createRes));

  const replayRes1 = await MobileShell.replayWorkspace(storage);
  const createdTask = replayRes1.TAG === 'Ok' ? Array.from(replayRes1._0.tasks.values())[0] : null;
  const logRes = createdTask
    ? await MobileShell.logWorkSession(
        storage,
        d1._0,
        createdTask.id,
        1700000002000.0,
        1700001502000.0,
        '25m focus',
        1700001502000.0,
      )
    : { TAG: 'Error', _0: 'no task' };
  assert('MobileShell.logWorkSession succeeds', logRes.TAG === 'Ok', JSON.stringify(logRes));

  const replayRes = await MobileShell.replayWorkspace(storage);
  const summary = replayRes.TAG === 'Ok' ? MobileShell.workspaceSummary(replayRes._0) : null;
  assert(
    'MobileShell.replayWorkspace restores created project, task, and work session',
    replayRes.TAG === 'Ok' && summary && summary.taskCount === 1 && summary.projectCount === 1 && summary.workSessionCount === 1,
    JSON.stringify(summary),
  );

  // 3. Corrupt JSON in operations fails replay instead of silently dropping data
  fakeDb.tables.get('operations').set('corrupt-op', '{not-json');
  const corruptRes = await MobileShell.replayWorkspace(storage);
  assert(
    'MobileShell.replayWorkspace rejects corrupt SQLite rows',
    corruptRes.TAG === 'Error',
    JSON.stringify(corruptRes),
  );

  return { passed, failed };
}
