'use strict';

const fs = require('node:fs');
const os = require('node:os');
const { execFileSync } = require('node:child_process');

if (process.argv.length !== 6) {
	throw new Error('Usage: node Write-TargetManifest.js <versions.json> <target> <compiler> <output>');
}

const [versionsPath, target, compiler, output] = process.argv.slice(2);
const versions = JSON.parse(fs.readFileSync(versionsPath, 'utf8').replace(/^\uFEFF/, ''));
const [platform, arch] = target.split('-');
let compilerVersion = compiler;
try {
	compilerVersion = execFileSync(compiler, ['--version'], { encoding: 'utf8' }).split(/\r?\n/, 1)[0];
} catch {}

const manifest = {
	schemaVersion: 2,
	package: `${versions.packageName}@${versions.packageVersion}`,
	target: `electron-v${versions.electronVersion}-${target}`,
	platform,
	arch,
	napi: versions.napiVersion,
	sources: {
		betterSqlite3: versions.betterSqlite3Version,
		sqlcipher: versions.sqlcipherVersion,
		openssl: versions.opensslVersion,
	},
	toolchain: {
		host: `${os.platform()}-${os.arch()}`,
		compiler: compilerVersion,
		node: versions.nodeVersion,
		nodeGyp: versions.nodeGypVersion,
		nodeAddonApi: versions.nodeAddonApiVersion,
	},
	crypto: {
		provider: 'OpenSSL',
		linkage: 'static',
		assembly: 'disabled',
	},
};

if (platform === 'darwin') manifest.macosDeploymentTarget = versions.macosDeploymentTarget;
if (platform === 'linux') manifest.glibcMaximum = versions.glibcMaximum;
fs.writeFileSync(output, `${JSON.stringify(manifest, null, 2)}\n`);
