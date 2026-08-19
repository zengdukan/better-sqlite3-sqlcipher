'use strict';

const fs = require('node:fs');
const path = require('node:path');

const runtime = process.argv[2];
if (!runtime) throw new Error('Usage: Enable-ElectronBrowserSnapshot.js <electron-runtime-directory>');

const executable = path.resolve(runtime, 'electron.exe');
const defaultSnapshot = path.resolve(runtime, 'v8_context_snapshot.bin');
const browserSnapshot = path.resolve(runtime, 'browser_v8_context_snapshot.bin');
for (const file of [executable, defaultSnapshot]) {
	if (!fs.statSync(file, { throwIfNoEntry: false })?.isFile()) throw new Error(`Missing Electron runtime file: ${file}`);
}

const sentinel = Buffer.from('dL7pKGdnNz796PbbjQWNKmHXBZaB9tsX', 'ascii');
const binary = fs.readFileSync(executable);
const sentinelOffset = binary.indexOf(sentinel);
if (sentinelOffset < 0 || binary.indexOf(sentinel, sentinelOffset + 1) >= 0) {
	throw new Error('Expected exactly one Electron fuse sentinel.');
}

const wireOffset = sentinelOffset + sentinel.length;
const version = binary[wireOffset];
const length = binary[wireOffset + 1];
const loadBrowserSnapshotIndex = 6;
if (version !== 1 || length <= loadBrowserSnapshotIndex) {
	throw new Error(`Unsupported Electron fuse wire: version=${version}, length=${length}`);
}

const stateOffset = wireOffset + 2 + loadBrowserSnapshotIndex;
const disabled = '0'.charCodeAt(0);
const enabled = '1'.charCodeAt(0);
if (binary[stateOffset] !== disabled && binary[stateOffset] !== enabled) {
	throw new Error(`Unexpected browser snapshot fuse state: 0x${binary[stateOffset].toString(16)}`);
}

fs.copyFileSync(defaultSnapshot, browserSnapshot);
if (binary[stateOffset] === disabled) {
	const handle = fs.openSync(executable, 'r+');
	try {
		fs.writeSync(handle, Buffer.from([enabled]), 0, 1, stateOffset);
	} finally {
		fs.closeSync(handle);
	}
}

console.log('Enabled Electron browser-specific V8 snapshot for the Windows CI smoke runtime.');
