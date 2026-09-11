'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { pipeline } = require('node:stream/promises');
const { Readable } = require('node:stream');
const tar = require('tar');
const { install, markerPath, cacheDir, checksum } = require('../lib/install');
const { sha256, byteLimit } = require('../lib/download');
const { extract } = require('../lib/extract');

async function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'infomatrix-install-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const source = path.join(root, 'source');
  fs.mkdirSync(path.join(source, 'InfoMatrix-linux'), { recursive: true });
  fs.writeFileSync(path.join(source, 'InfoMatrix-linux/InfoMatrix'), '#!/bin/sh\nexit 0\n', { mode: 0o755 });
  const archive = path.join(root, 'artifact.tar.gz');
  await tar.c({ gzip: true, cwd: source, file: archive }, ['InfoMatrix-linux']);
  const digest = await sha256(archive);
  const io = {
    text: async () => `${digest}  InfoMatrix-linux-x64.tar.gz\n`,
    download: async (_url, target) => fs.copyFileSync(archive, target),
  };
  return { root, archive, io };
}

test('custom directory and version use their own validated installation marker', async (t) => {
  const { root, io } = await fixture(t);
  const options = { platform: 'linux', arch: 'x64', version: '1.2.3', installDir: path.join(root, 'installed') };
  assert.equal((await install(options, io)).alreadyInstalled, false);
  assert.equal(JSON.parse(fs.readFileSync(markerPath(options.installDir))).version, '1.2.3');
  const offline = { text: async () => { throw Error('Must not download a valid cache'); } };
  assert.equal((await install(options, offline)).alreadyInstalled, true);
  assert.notEqual(cacheDir('1.2.3', 'linux', 'x64'), cacheDir('1.2.4', 'linux', 'x64'));
});

test('a failed forced reinstall preserves the working installation', async (t) => {
  const { root, io } = await fixture(t);
  const options = { platform: 'linux', arch: 'x64', installDir: path.join(root, 'installed') };
  await install(options, io);
  const marker = fs.readFileSync(markerPath(options.installDir), 'utf8');
  await assert.rejects(install({ ...options, force: true }, { ...io, download: async (_url, file) => fs.writeFileSync(file, 'corrupted') }), /Checksum mismatch/);
  assert.equal(fs.readFileSync(markerPath(options.installDir), 'utf8'), marker);
  assert.ok(fs.existsSync(path.join(options.installDir, 'InfoMatrix-linux/InfoMatrix')));
});

test('force never removes an unrelated directory', async (t) => {
  const { root, io } = await fixture(t);
  const dir = path.join(root, 'documents'); fs.mkdirSync(dir); fs.writeFileSync(path.join(dir, 'keep.txt'), 'User data');
  await assert.rejects(install({ platform: 'linux', arch: 'x64', installDir: dir, force: true }, io), /not owned/);
  assert.equal(fs.readFileSync(path.join(dir, 'keep.txt'), 'utf8'), 'User data');
});

test('missing executable never creates a valid marker', async (t) => {
  const { root, io } = await fixture(t);
  const archive = path.join(root, 'empty.tar.gz');
  fs.writeFileSync(path.join(root, 'README.txt'), 'No executable');
  await tar.c({ gzip: true, cwd: root, file: archive }, ['README.txt']);
  const digest = await sha256(archive);
  const dir = path.join(root, 'missing');
  await assert.rejects(install({ platform: 'linux', arch: 'x64', installDir: dir }, {
    ...io, text: async () => `${digest}  InfoMatrix-linux-x64.tar.gz`, download: async (_url, file) => fs.copyFileSync(archive, file),
  }), /missing/);
  assert.equal(fs.existsSync(markerPath(dir)), false);
});

test('archive links cannot write outside the staging directory', async (t) => {
  const { root } = await fixture(t);
  const source = path.join(root, 'links'); fs.mkdirSync(source);
  fs.symlinkSync(root, path.join(source, 'escape'));
  const archive = path.join(root, 'link.tar.gz');
  await tar.c({ gzip: true, cwd: source, file: archive }, ['escape']);
  await assert.rejects(extract(archive, path.join(root, 'extracted'), 'linux'), /Unsupported/);
  assert.equal(fs.existsSync(path.join(root, 'extracted/escape')), false);
});

test('checksum format and byte budgets are enforced', async () => {
  assert.throws(() => checksum('not-a-sha  app.zip', 'app.zip'), /No valid checksum/);
  assert.equal(checksum('a'.repeat(64) + ' *app.zip', 'app.zip'), 'a'.repeat(64));
  await assert.rejects(pipeline(Readable.from([Buffer.alloc(9)]), byteLimit(8), async function* (input) { for await (const chunk of input) yield chunk; }), /exceeds/);
});
