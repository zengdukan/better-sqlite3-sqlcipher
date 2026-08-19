'use strict';

const fs = require('node:fs');
const path = require('node:path');

if (process.argv.length !== 4) {
	throw new Error('Usage: node Configure-Package.js <package-directory> <versions.json>');
}

const packageDirectory = path.resolve(process.argv[2]);
const versions = JSON.parse(fs.readFileSync(path.resolve(process.argv[3]), 'utf8').replace(/^\uFEFF/, ''));
const packagePath = path.join(packageDirectory, 'package.json');
const packageJson = JSON.parse(fs.readFileSync(packagePath, 'utf8').replace(/^\uFEFF/, ''));

packageJson.name = versions.packageName;
packageJson.version = versions.packageVersion;
packageJson.description = 'better-sqlite3 with statically linked SQLCipher and OpenSSL for Electron';
packageJson.exports = {
	'.': './lib/index.js',
	'./linux-x64': './lib/linux-x64.js',
	'./linux-arm64': './lib/linux-arm64.js',
	'./darwin-x64': './lib/darwin-x64.js',
	'./darwin-arm64': './lib/darwin-arm64.js',
	'./win32-x64': './lib/win32-x64.js',
	'./package.json': './package.json',
};
packageJson.files = [
	'lib/**',
	'prebuilds/*.node',
	'BUILD-MANIFEST.json',
	'THIRD_PARTY_NOTICES.md',
	'licenses/**',
];
packageJson.gypfile = false;
packageJson.dependencies = {};
packageJson.devDependencies = {};
packageJson.scripts = {};
delete packageJson.os;
delete packageJson.cpu;

fs.writeFileSync(packagePath, `${JSON.stringify(packageJson, null, 2)}\n`);
