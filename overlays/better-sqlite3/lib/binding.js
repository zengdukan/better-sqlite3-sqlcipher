'use strict';
const fs = require('fs');
const path = require('path');

const PREBUILD_TARGETS = new Set([
	'win32-x64',
	'darwin-x64',
	'darwin-arm64',
	'linux-x64',
	'linux-arm64',
]);
let DEFAULT_ADDON;

function getBinding(nativeBinding) {
	if (typeof nativeBinding === 'string') {
		const requireFunc = typeof __non_webpack_require__ === 'function' ? __non_webpack_require__ : require;
		return requireFunc(path.resolve(nativeBinding).replace(/(\.node)?$/, '.node'));
	}
	if (typeof nativeBinding === 'object' && nativeBinding !== null) return nativeBinding;
	if (DEFAULT_ADDON) return DEFAULT_ADDON;

	let filename = getPrebuildPath();
	if (filename) return DEFAULT_ADDON = require(filename);

	filename = path.join(__dirname, '..', 'build', 'Debug', 'better_sqlite3.node');
	if (!fs.existsSync(filename)) filename = path.join(__dirname, '..', 'build', 'Release', 'better_sqlite3.node');
	if (fs.existsSync(filename)) return DEFAULT_ADDON = require(filename);

	throw new Error(
		`No @notera/sqlcipher native binding is available for ${process.platform}-${process.arch}. ` +
		'Version 13.0.3-sqlcipher.4.17.0 supports Electron 42.9.3 on ' +
		Array.from(PREBUILD_TARGETS).join(', ') + '.'
	);
}

function getPrebuildPath() {
	if (PREBUILD_TARGETS.has(`${process.platform}-${process.arch}`)) {
		const filename = path.join(__dirname, '..', 'prebuilds', `${process.platform}-${process.arch}.node`);
		if (fs.existsSync(filename)) return filename;
	}
	return null;
}

exports.getBinding = getBinding;
exports.getPrebuildPath = getPrebuildPath;

if (require.main === module) process.stdout.write(getPrebuildPath() ? '1' : '0');
