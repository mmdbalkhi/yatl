import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const workerPath = path.resolve(__dirname, '../../proxy/src/worker.res.mjs');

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

  if (!fs.existsSync(workerPath)) {
    console.log('SKIP: proxy/src/worker.res.mjs not built yet');
    return { passed, failed };
  }

  const mod = await import(workerPath);
  assert('proxy exports default.fetch', typeof mod.default?.fetch === 'function', 'missing default.fetch');

  const env = {
    ALLOWED_ORIGIN: 'https://yatl.example',
    ALLOWED_TARGETS: 'https://cloud.example.com/dav',
  };

  // 1. Malformed URL returns 400 (no uncaught exception)
  const badUrlRes = await mod.default.fetch(new Request('https://proxy.example/?target=not-a-url'), env);
  assert('proxy returns 400 on malformed target URL', badUrlRes.status === 400, `got ${badUrlRes.status}`);

  // 2. Prefix-bypass domain and sibling path are blocked (403)
  const evilHost = await mod.default.fetch(
    new Request('https://proxy.example/?target=https://cloud.example.com.evil.com/dav/x'),
    env,
  );
  assert('proxy blocks lookalike domain bypass', evilHost.status === 403, `got ${evilHost.status}`);

  const siblingPath = await mod.default.fetch(
    new Request('https://proxy.example/?target=https://cloud.example.com/dav-admin/x'),
    env,
  );
  assert('proxy blocks sibling path prefix bypass', siblingPath.status === 403, `got ${siblingPath.status}`);

  // 3. Upstream 204 No Content succeeds without throwing
  const origFetch = globalThis.fetch;
  globalThis.fetch = async () => new Response(null, { status: 204, headers: { ETag: '"abc"' } });
  try {
    const res204 = await mod.default.fetch(
      new Request('https://proxy.example/?target=https://cloud.example.com/dav/manifest.enc', {
        method: 'PUT',
        body: 'ciphertext',
      }),
      env,
    );
    assert(
      'proxy handles upstream 204 No Content without crashing',
      res204.status === 204 && res204.headers.get('Access-Control-Allow-Origin') === 'https://yatl.example',
      `got ${res204.status}`,
    );
  } finally {
    globalThis.fetch = origFetch;
  }

  return { passed, failed };
}
