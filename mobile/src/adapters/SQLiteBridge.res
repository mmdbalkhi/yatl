// SQLiteBridge.res
// SQLite implementation of StorageBridge.Bridge for React Native Android.
//
// Wraps react-native-sqlite-storage, providing key-value tables per store
// and atomic batch transactions. Each store maps to a SQLite table:
//   CREATE TABLE IF NOT EXISTS <store> (key TEXT PRIMARY KEY, value TEXT)
//
// All store names come from Migrations.Stores (Core). The bridge is storage
// logic only: it persists the JSON that SyncCodecs produces, and knows
// nothing about domain models.

open Storage

type rawDb

type openDatabaseOptions = {name: string, location: string}
type deleteDatabaseOptions = {name: string, location: string}
type sqlStatement = {sql: string, params: array<string>}
type sqlRows = {rows: array<dict<string>>}

let openDatabase: openDatabaseOptions => rawDb = %raw(`
  function (opts) {
    const SQLiteMod = require("react-native-sqlite-storage");
    const SQLite = SQLiteMod && SQLiteMod.default ? SQLiteMod.default : SQLiteMod;
    if (!SQLite || typeof SQLite.openDatabase !== "function") {
      throw new Error(
        "SQLite.openDatabase missing (mod=" + typeof SQLiteMod +
        ", keys=" + Object.keys(SQLite || {}).join(",") + ")"
      );
    }
    return SQLite.openDatabase(opts);
  }
`)

let deleteDatabaseFile: deleteDatabaseOptions => promise<unit> = %raw(`
  function (opts) {
    const SQLiteMod = require("react-native-sqlite-storage");
    const SQLite = SQLiteMod && SQLiteMod.default ? SQLiteMod.default : SQLiteMod;
    return SQLite.deleteDatabase(opts);
  }
`)

let closeDatabase: rawDb => unit = %raw(`function (db) { db.close(); }`)

let execSql: (
  rawDb,
  string,
  array<string>,
) => promise<result<sqlRows, string>> = %raw(`
  function (db, sql, params) {
    return new Promise((resolve) => {
      let settled = false;
      const done = (v) => { if (!settled) { settled = true; resolve(v); } };
      db.transaction(
        (tx) => {
          tx.executeSql(
            sql,
            params,
            (_tx, results) => {
              try {
                const rows = [];
                for (let i = 0; i < results.rows.length; i++) {
                  rows.push(results.rows.item(i));
                }
                done({TAG: "Ok", _0: {rows}});
              } catch (e) {
                done({TAG: "Error", _0: (e && e.message) || String(e)});
              }
            },
            (_tx, err) => {
              done({TAG: "Error", _0: (err && err.message) || String(err)});
              return true;
            },
          );
        },
        (err) => done({TAG: "Error", _0: (err && err.message) || String(err)}),
      );
    });
  }
`)

let execSqlAffected: (
  rawDb,
  string,
  array<string>,
) => promise<result<int, string>> = %raw(`
  function (db, sql, params) {
    return new Promise((resolve) => {
      db.executeSql(
        sql,
        params,
        (a, b) => {
          try {
            const results = b && b.rowsAffected !== undefined ? b : a;
            resolve({TAG: "Ok", _0: (results && results.rowsAffected) || 0});
          } catch (e) {
            resolve({TAG: "Error", _0: (e && e.message) || String(e)});
          }
        },
        (a, b) => {
          const err = b !== undefined ? b : a;
          resolve({TAG: "Error", _0: (err && err.message) || String(err)});
        },
      );
    });
  }
`)

let withTransaction: (
  rawDb,
  array<sqlStatement>,
) => promise<result<unit, string>> = %raw(`
  function (db, statements) {
    return new Promise((resolve) => {
      if (!db || typeof db.transaction !== "function") {
        resolve({TAG: "Error", _0: "db.transaction missing (db=" + typeof db + ", keys=" + Object.keys(db || {}).join(",") + ")"});
        return;
      }
      let failed = false;
      db.transaction(
        (tx) => {
          let i = 0;
          const next = () => {
            if (i >= statements.length) {
              return;
            }
            const {sql, params} = statements[i++];
            tx.executeSql(sql, params, () => next(), (_tx, err) => {
              failed = true;
              resolve({TAG: "Error", _0: (err && err.message) || String(err)});
              return true;
            });
          };
          next();
        },
        (err) => {
          if (!failed) {
            failed = true;
            resolve({TAG: "Error", _0: (err && err.message) || String(err)});
          }
        },
        () => {
          if (!failed) {
            resolve({TAG: "Ok", _0: undefined});
          }
        },
      );
    });
  }
`)

// promiseThen: chain a ReScript result-producing callback over a promise.
let promiseThen: (
  promise<result<'a, 'e>>,
  result<'a, 'e> => promise<result<'b, 'e>>,
) => promise<result<'b, 'e>> = %raw(`function (p, f) { return p.then(f); }`)

let jsonToString: JSON.t => string = %raw(`function (j) { return JSON.stringify(j); }`)

let stringToJson: string => result<JSON.t, string> = %raw(`
  function (s) {
    try {
      return {TAG: "Ok", _0: JSON.parse(s)};
    } catch (e) {
      return {TAG: "Error", _0: (e && e.message) || String(e)};
    }
  }
`)

let dbName = "yatl"
let location = "default"

let allStores: array<string> = [
  "settings",
  "devices",
  "operations",
  "snapshots",
  "syncState",
  "conflicts",
  "projects",
  "tasks",
  "plans",
  "dependencies",
  "workSessions",
  "activityEvents",
  "metadata",
]

let ensureTables: (rawDb) => promise<result<unit, string>> = (raw) => {
  let statements =
    allStores
    ->Array.map(store =>
      {
        sql: `CREATE TABLE IF NOT EXISTS ${store} (key TEXT PRIMARY KEY, value TEXT)`,
        params: [],
      },
    )
  withTransaction(raw, statements)
}

// Bridge-compatible surface (matches StorageBridge.Bridge).
// Kept unsealed so `type t` and values are directly referenceable from
// MobileShell.res without a functor.

type t = {db: rawDb}

let openStore = (_: unit) => {
  let raw = openDatabase({name: dbName, location})
  promiseThen(
    ensureTables(raw),
    (res) =>
      switch res {
      | Ok(()) => Promise.resolve(Ok({db: raw}))
      | Error(e) => Promise.resolve(Error(e))
      },
  )
}

let close = (db: t): unit =>
  closeDatabase(db.db)

let getItem = (db: t, store: string, key: string) => {
  promiseThen(
    execSql(db.db, `SELECT value FROM ${store} WHERE key = ?`, [key]),
    (rows) =>
      switch rows {
      | Error(e) => Promise.resolve(Error(e))
      | Ok({rows: rowsArr}) =>
        switch Array.length(rowsArr) {
        | 0 => Promise.resolve(Ok(None))
        | 1 =>
          switch rowsArr->Array.getUnsafe(0)->Dict.get("value") {
          | Some(valueStr) =>
            switch stringToJson(valueStr) {
            | Ok(json) => Promise.resolve(Ok(Some(json)))
            | Error(e) =>
              Promise.resolve(
                Error(`Decode failed for key "${key}" in store "${store}": ${e}`),
              )
            }
          | _ => Promise.resolve(Ok(None))
          }
        | _ =>
          Promise.resolve(
            Error(`Multiple rows found for key "${key}" in store "${store}".`),
          )
        }
      },
  )
}

let setItem = (db: t, store: string, key: string, value: JSON.t) => {
  let jsonStr = jsonToString(value)
  promiseThen(
    withTransaction(
      db.db,
      [{sql: `INSERT OR REPLACE INTO ${store} (key, value) VALUES (?, ?)`, params: [key, jsonStr]}],
    ),
    (res) =>
      switch res {
      | Ok(()) => Promise.resolve(Ok(()))
      | Error(e) => Promise.resolve(Error(e))
      },
  )
}

let removeItem = (db: t, store: string, key: string) => {
  promiseThen(
    withTransaction(
      db.db,
      [{sql: `DELETE FROM ${store} WHERE key = ?`, params: [key]}],
    ),
    (res) =>
      switch res {
      | Ok(()) => Promise.resolve(Ok(()))
      | Error(e) => Promise.resolve(Error(e))
      },
  )
}

let getAll = (db: t, store: string) => {
  promiseThen(
    execSql(db.db, `SELECT key, value FROM ${store}`, []),
    (rows) =>
      switch rows {
      | Error(e) => Promise.resolve(Error(e))
      | Ok({rows: rowsArr}) =>
        let out = []
        let decodeErr = ref(None)
        rowsArr->Array.forEach(row =>
          if Option.isNone(decodeErr.contents) {
            switch (Dict.get(row, "key"), Dict.get(row, "value")) {
            | (Some(key), Some(value)) =>
              switch stringToJson(value) {
              | Ok(json) => Array.push(out, (key, json))
              | Error(e) => decodeErr := Some(`Decode failed for key "${key}" in store "${store}": ${e}`)
              }
            | _ => decodeErr := Some(`Malformed row in store "${store}".`)
            }
          },
        )
        switch decodeErr.contents {
        | Some(err) => Promise.resolve(Error(err))
        | None => Promise.resolve(Ok(out))
        }
      },
  )
}

let addIfAbsent = (db: t, store: string, key: string, value: JSON.t) => {
  let jsonStr = jsonToString(value)
  promiseThen(
    execSqlAffected(
      db.db,
      `INSERT OR IGNORE INTO ${store} (key, value) VALUES (?, ?)`,
      [key, jsonStr],
    ),
    (res) =>
      switch res {
      | Error(e) => Promise.resolve(Error(e))
      | Ok(affected) => Promise.resolve(Ok(affected == 1))
      },
  )
}

let commitBatch = (
  db: t,
  _storeNames: array<string>,
  ops: array<StorageBridge.batchOp>,
) => {
  let statements =
    ops->Array.reduce(
      [],
      (acc, op: StorageBridge.batchOp) =>
        switch (op.kind, op.key, op.value) {
        | ("put", Some(key), Some(value)) =>
          Array.push(
            acc,
            {
              sql: `INSERT OR REPLACE INTO ${op.store} (key, value) VALUES (?, ?)`,
              params: [key, jsonToString(value)],
            },
          );
          acc
        | ("add", Some(key), Some(value)) =>
          Array.push(
            acc,
            {
              sql: `INSERT OR IGNORE INTO ${op.store} (key, value) VALUES (?, ?)`,
              params: [key, jsonToString(value)],
            },
          );
          acc
        | ("delete", Some(key), None) =>
          Array.push(acc, {sql: `DELETE FROM ${op.store} WHERE key = ?`, params: [key]});
          acc
        | ("clear", None, None) =>
          Array.push(acc, {sql: `DELETE FROM ${op.store}`, params: []});
          acc
        | _ => acc
        },
      )
  promiseThen(
    withTransaction(db.db, statements),
    (res) =>
      switch res {
      | Ok(()) => Promise.resolve(Ok(ops->Array.map(_ => JSON.Encode.null)))
      | Error(e) => Promise.resolve(Error(e))
      },
  )
}

let deleteDatabase = (name: string): promise<result<unit, string>> => {
  deleteDatabaseFile({name, location})
  ->Promise.thenResolve(() => Ok(()))
  ->Promise.catch(err => {
    let msg = switch Exn.asJsExn(err)->Option.flatMap(Exn.message) {
    | Some(m) => m
    | None => "Failed to delete database"
    }
    Promise.resolve(Error(msg))
  })
}
