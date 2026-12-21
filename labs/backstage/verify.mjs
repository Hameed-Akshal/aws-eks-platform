import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { setTimeout as delay } from 'node:timers/promises';

const backend = 'http://127.0.0.1:7007';
const skeleton = new URL('./templates/starter/skeleton/', import.meta.url);

async function api(path, options = {}) {
  const response = await fetch(backend + path, {
    ...options, signal: AbortSignal.timeout(5000),
  });
  if (!response.ok) {
    throw new Error(`${path} returned HTTP ${response.status}: ${await response.text()}`);
  }
  return response.json();
}

async function catalogReady() {
  let lastError;
  for (let attempt = 0; attempt < 45; attempt++) {
    try {
      const auth = await api('/api/auth/guest/refresh', {
        headers: { Origin: 'http://localhost:3000' },
      });
      assert.ok(auth.backstageIdentity?.token, 'Expected a local guest identity');
      const headers = { Authorization: `Bearer ${auth.backstageIdentity.token}` };
      const components = await api('/api/catalog/entities?filter=kind%3DComponent', { headers });
      const template = await api('/api/catalog/entities/by-name/template/default/starter-service', { headers });
      assert.deepEqual(components.map(entity => entity.metadata.name), ['color-app']);
      assert.deepEqual(new Set(components[0].metadata.tags), new Set(['green', 'red', 'yellow', 'kind']));
      return { headers, template };
    } catch (error) {
      lastError = error;
      await delay(1000);
    }
  }
  throw lastError;
}

const { headers, template } = await catalogReady();
console.log('Catalog contains one color-app Component with all three color tags.');

const directoryContents = await Promise.all((await readdir(skeleton)).map(async name => ({
  path: `skeleton/${name}`,
  base64Content: (await readFile(new URL(name, skeleton))).toString('base64'),
})));
const result = await api('/api/scaffolder/v2/dry-run', {
  method: 'POST',
  headers: { ...headers, 'Content-Type': 'application/json' },
  body: JSON.stringify({ template, values: { name: 'starter-check' }, directoryContents }),
});
const files = new Map(result.directoryContents.map(file => [
  file.path, Buffer.from(file.base64Content, 'base64').toString('utf8'),
]));
assert.deepEqual([...files.keys()].sort(), ['README.md', 'catalog-info.yaml', 'package.json', 'server.mjs']);
assert.equal(JSON.parse(files.get('package.json')).name, 'starter-check');
assert.match(files.get('catalog-info.yaml'), /^  name: starter-check$/m);
assert.match(files.get('README.md'), /^# starter-check$/m);

const scratch = await mkdtemp(join(tmpdir(), 'color-starter-'));
let child;
let reader;
try {
  for (const [name, content] of files) {
    await writeFile(join(scratch, name), content);
  }
  child = spawn(process.execPath, [join(scratch, 'server.mjs')], {
    env: { ...process.env, PORT: '0' }, stdio: ['ignore', 'pipe', 'inherit'],
  });
  reader = createInterface({ input: child.stdout });
  const [port] = await once(reader, 'line', { signal: AbortSignal.timeout(10000) });
  assert.match(port, /^\d+$/);
  const response = await fetch(`http://127.0.0.1:${port}/healthz`, { signal: AbortSignal.timeout(4000) });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { service: 'starter-check', status: 'ok' });
  console.log('Backstage rendered the starter files, and the generated service passed its health check.');
} finally {
  reader?.close();
  child?.kill();
  await rm(scratch, { recursive: true, force: true });
}
