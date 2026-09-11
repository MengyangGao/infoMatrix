'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { pipeline } = require('stream/promises');
const tar = require('tar');
const yauzl = require('yauzl');
const { byteLimit } = require('./download');
const MAX_UNPACKED_BYTES = 1024 * 1024 * 1024;

function safePath(name, destination) {
  if (name.includes('\\') || name.includes('\0') || name.split('/').includes('..') || path.posix.isAbsolute(name) || /^[a-z]:/i.test(name)) {
    throw new Error(`Unsafe archive path: ${name}`);
  }
  const target = path.resolve(destination, name);
  if (target !== destination && !target.startsWith(destination + path.sep)) throw new Error('Archive escapes its destination');
  return target;
}
async function unzip(file, destination) {
  return new Promise((resolve, reject) => {
    yauzl.open(file, { lazyEntries: true, validateEntrySizes: true }, (error, archive) => {
      if (error) return reject(error);
      let total = 0; let count = 0;
      const fail = (failure) => { archive.close(); reject(failure); };
      archive.on('error', fail);
      archive.on('end', resolve);
      archive.on('entry', async (entry) => {
        try {
          if (++count > 20_000 || (total += entry.uncompressedSize) > MAX_UNPACKED_BYTES) throw new Error('Archive exceeds extraction limits');
          const target = safePath(entry.fileName, destination);
          const mode = entry.externalFileAttributes >>> 16;
          if ((mode & 0xf000) === 0xa000) throw new Error('Archive symbolic links are not supported');
          if (entry.fileName.endsWith('/')) fs.mkdirSync(target, { recursive: true });
          else {
            fs.mkdirSync(path.dirname(target), { recursive: true });
            const stream = await new Promise((yes, no) => archive.openReadStream(entry, (err, value) => err ? no(err) : yes(value)));
            await pipeline(stream, byteLimit(entry.uncompressedSize), fs.createWriteStream(target, { flags: 'wx', mode: (mode & 0o777) || 0o644 }));
          }
          archive.readEntry();
        } catch (failure) { fail(failure); }
      });
      archive.readEntry();
    });
  });
}
async function extract(file, destination, platform) {
  destination = path.resolve(destination);
  fs.mkdirSync(destination, { recursive: true, mode: 0o700 });
  if (platform === 'darwin' || platform === 'win32') return unzip(file, destination);
  if (platform !== 'linux') throw new Error(`Unsupported platform: ${platform}`);
  let rejected;
  let count = 0;
  const unpack = tar.x({ cwd: destination, strict: true, preservePaths: false, chmod: true,
    filter(name, entry) {
      try {
        safePath(name, destination);
        if (++count > 20_000 || !['File', 'Directory'].includes(entry.type) || entry.size > MAX_UNPACKED_BYTES) throw new Error('Unsupported or oversized archive entry');
        entry.mode &= 0o777;
        return true;
      } catch (error) { rejected = error; return false; }
    },
  });
  await pipeline(fs.createReadStream(file), zlib.createGunzip(), byteLimit(MAX_UNPACKED_BYTES), unpack);
  if (rejected) throw rejected;
}
module.exports = { extract };
