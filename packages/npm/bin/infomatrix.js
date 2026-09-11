#!/usr/bin/env node
'use strict';
const { launch } = require('../lib/launcher');
const version = require('../package.json').version;
const args = process.argv.slice(2);
if (args.includes('--version')) console.log(version);
else if (args.includes('--help') || args.includes('-h')) console.log('InfoMatrix — download and launch the desktop reader.\n\nUsage: infomatrix [app arguments]\n       infomatrix --version');
else launch(args).then((code) => { process.exitCode = code; }).catch((error) => { console.error(error.message); process.exitCode = 1; });
