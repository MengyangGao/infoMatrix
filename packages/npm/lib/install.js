'use strict';
const crypto = require('crypto');
const fs = require('fs');
const os = require('os');
const path = require('path');
const transport = require('./download');
const { extract } = require('./extract');
const { resolvePlatform, releaseUrl, executablePath } = require('./platform');
const VERSION = require('../package.json').version;
const OWNER = 'InfoMatrix-installer-v1';

function cacheDir(version = VERSION, platform = process.platform, arch = process.arch) {
  if (!/^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/.test(version)) throw new Error('Invalid release version');
  resolvePlatform(platform, arch);
  return path.join(os.homedir(), '.cache', 'infomatrix-cli', version, `${platform}-${arch}`);
}
function markerPath(installDir = cacheDir()) { return path.join(installDir, '.installed'); }
function readMarker(installDir) {
  try { return JSON.parse(fs.readFileSync(markerPath(installDir), 'utf8')); }
  catch { return null; }
}
function checksum(text, artifact) {
  for (const line of text.split(/\r?\n/)) {
    const match = /^([a-fA-F0-9]{64})\s+\*?(.+)$/.exec(line.trim());
    if (match && match[2] === artifact) return match[1].toLowerCase();
  }
  throw new Error(`No valid checksum for ${artifact}`);
}
function acquireLock(file) {
  try { fs.writeFileSync(file, JSON.stringify({ owner: OWNER, pid: process.pid }), { flag: 'wx', mode: 0o600 }); }
  catch (error) {
    if (error.code !== 'EEXIST') throw error;
    let lock;
    try { lock = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { throw new Error(`Invalid installation lock: ${file}`); }
    if (lock.owner !== OWNER || !Number.isInteger(lock.pid) || lock.pid < 1) throw new Error(`Unrecognized installation lock: ${file}`);
    try { process.kill(lock.pid, 0); }
    catch (failure) {
      if (failure.code === 'ESRCH') { fs.unlinkSync(file); return acquireLock(file); }
      throw failure;
    }
    throw new Error('Another InfoMatrix installation is in progress; retry when it finishes');
  }
}

// The optional transport argument permits deterministic offline installer tests.
async function install(options = {}, io = transport) {
  const platform = options.platform || process.platform;
  const arch = options.arch || process.arch;
  const version = options.version || VERSION;
  const defaultDir = cacheDir(version, platform, arch);
  const installDir = path.resolve(options.installDir || defaultDir);
  const { artifact, checksumFile } = resolvePlatform(platform, arch);
  fs.mkdirSync(path.dirname(installDir), { recursive: true });
  const lockFile = installDir + '.install-lock';
  acquireLock(lockFile);
  let staging;
  let backup;
  try {
    const marker = readMarker(installDir);
    if (fs.existsSync(installDir) && fs.readdirSync(installDir).length && marker?.owner !== OWNER) {
      throw new Error('Refusing to replace a nonempty directory not owned by the InfoMatrix installer');
    }
    if (!options.force && marker?.version === version && marker.platform === platform && marker.arch === arch && fs.existsSync(executablePath(installDir, platform, arch))) {
      return { installDir, alreadyInstalled: true };
    }
    staging = fs.mkdtempSync(path.join(path.dirname(installDir), '.infomatrix-stage-'));
    const archive = path.join(staging, artifact);
    const expected = checksum(await io.text(releaseUrl(version, checksumFile)), artifact);
    await io.download(releaseUrl(version, artifact), archive);
    const actual = await transport.sha256(archive);
    if (actual !== expected) throw new Error(`Checksum mismatch for ${artifact}`);
    const unpacked = path.join(staging, 'unpacked');
    await extract(archive, unpacked, platform);
    const target = executablePath(unpacked, platform, arch);
    if (!fs.existsSync(target)) throw new Error(`Archive is missing ${path.basename(target)}`);
    if (platform === 'linux') fs.chmodSync(target, 0o755);
    fs.writeFileSync(markerPath(unpacked), JSON.stringify({ owner: OWNER, version, platform, arch, sha256: actual }) + '\n');
    if (fs.existsSync(installDir)) {
      backup = installDir + '.backup-' + crypto.randomUUID();
      fs.renameSync(installDir, backup);
    }
    try { fs.renameSync(unpacked, installDir); }
    catch (error) { if (backup) { fs.renameSync(backup, installDir); backup = null; } throw error; }
    if (backup) { fs.rmSync(backup, { recursive: true }); backup = null; }
    return { installDir, alreadyInstalled: false };
  } finally {
    if (staging) fs.rmSync(staging, { recursive: true, force: true });
    fs.unlinkSync(lockFile);
  }
}
module.exports = { install, cacheDir, markerPath, checksum };
