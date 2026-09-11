'use strict';
const https = require('https');
const fs = require('fs');
const crypto = require('crypto');
const { Transform } = require('stream');
const { pipeline } = require('stream/promises');

const MAX_DOWNLOAD_BYTES = 512 * 1024 * 1024;
function byteLimit(limit) {
  let size = 0;
  return new Transform({ transform(chunk, _encoding, callback) {
    size += chunk.length;
    callback(size > limit ? new Error(`Download exceeds ${limit} bytes`) : null, chunk);
  } });
}
function response(url, redirects = 0) {
  const target = new URL(url);
  if (target.protocol !== 'https:') return Promise.reject(new Error('Release downloads require HTTPS'));
  if (redirects > 5) return Promise.reject(new Error('Too many release download redirects'));
  return new Promise((resolve, reject) => {
    const request = https.get(target, { headers: { 'User-Agent': 'InfoMatrix-installer' }, signal: AbortSignal.timeout(300_000) }, (res) => {
      if ([301, 302, 303, 307, 308].includes(res.statusCode) && res.headers.location) {
        res.resume();
        resolve(response(new URL(res.headers.location, target), redirects + 1));
      } else if (res.statusCode !== 200) {
        res.resume(); reject(new Error(`Release download failed with HTTP ${res.statusCode}`));
      } else resolve(res);
    });
    request.setTimeout(30_000, () => request.destroy(new Error('Release download timed out')));
    request.on('error', reject);
  });
}
async function download(url, destination) {
  await pipeline(await response(url), byteLimit(MAX_DOWNLOAD_BYTES), fs.createWriteStream(destination, { flags: 'wx', mode: 0o600 }));
}
async function text(url) {
  const chunks = [];
  await pipeline(await response(url), byteLimit(64 * 1024), async (source) => {
    for await (const chunk of source) chunks.push(chunk);
  });
  return Buffer.concat(chunks).toString('utf8');
}
async function sha256(file) {
  const hash = crypto.createHash('sha256');
  for await (const chunk of fs.createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}
module.exports = { download, text, sha256, byteLimit };
