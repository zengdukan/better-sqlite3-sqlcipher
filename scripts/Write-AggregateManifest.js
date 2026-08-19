'use strict';

const fs = require('node:fs');
const path = require('node:path');

if (process.argv.length !== 5) {
	throw new Error('Usage: node Write-AggregateManifest.js <versions.json> <native-artifacts> <output>');
}

const [versionsPath, artifactsRoot, output] = process.argv.slice(2);
const versions = JSON.parse(fs.readFileSync(versionsPath, 'utf8').replace(/^\uFEFF/, ''));

function walk(directory) {
	return fs.readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
		const filename = path.join(directory, entry.name);
		return entry.isDirectory() ? walk(filename) : [filename];
	});
}

const artifactFiles = walk(artifactsRoot);
const manifests = artifactFiles
	.filter(filename => /^BUILD-MANIFEST-.+\.json$/.test(path.basename(filename)))
	.map(filename => JSON.parse(fs.readFileSync(filename, 'utf8').replace(/^\uFEFF/, '')));
const byTarget = new Map(manifests.map(manifest => [`${manifest.platform}-${manifest.arch}`, manifest]));
for (const target of versions.targets) {
	if (!byTarget.has(target)) throw new Error(`Missing build manifest for ${target}.`);
}
if (byTarget.size !== versions.targets.length) throw new Error('Unexpected target build manifest was supplied.');

function findArtifact(basename) {
	const matches = artifactFiles.filter(filename => path.basename(filename) === basename);
	if (matches.length !== 1) throw new Error(`Expected exactly one ${basename}, found ${matches.length}.`);
	return matches[0];
}

function verifyTarget(target) {
	const manifest = byTarget.get(target);
	const [platform, arch] = target.split('-');
	const smokeFilename = findArtifact(`electron-smoke-report-${target}.json`);
	const dependencyFilename = findArtifact(`native-dependencies-${target}.txt`);
	const smoke = JSON.parse(fs.readFileSync(smokeFilename, 'utf8').replace(/^\uFEFF/, ''));
	const expectedSmoke = {
		ok: true,
		electron: versions.electronVersion,
		node: versions.nodeVersion,
		napi: String(versions.napiVersion),
		platform,
		arch,
		cipherProvider: 'openssl',
	};
	for (const [key, expected] of Object.entries(expectedSmoke)) {
		if (smoke[key] !== expected) {
			throw new Error(`${target} smoke report has unexpected ${key}: expected ${expected}, got ${smoke[key]}.`);
		}
	}
	if (!String(smoke.cipherVersion).startsWith(versions.sqlcipherVersion)) {
		throw new Error(`${target} smoke report has an unexpected SQLCipher version.`);
	}
	if (!String(smoke.providerVersion).startsWith(`OpenSSL ${versions.opensslVersion}`)) {
		throw new Error(`${target} smoke report has an unexpected OpenSSL version.`);
	}
	if (!fs.readFileSync(dependencyFilename, 'utf8').trim()) {
		throw new Error(`${target} native dependency report is empty.`);
	}

	const nativeDependencies = {
		status: 'passed',
		report: path.basename(dependencyFilename),
		staticOpenSSL: true,
	};
	if (platform === 'win32') nativeDependencies.staticVisualCppRuntime = true;
	if (platform === 'darwin') nativeDependencies.macosDeploymentTarget = versions.macosDeploymentTarget;
	if (platform === 'linux') {
		nativeDependencies.staticLibstdcxx = true;
		nativeDependencies.staticLibgcc = true;
		nativeDependencies.glibcMaximum = versions.glibcMaximum;
	}

	return {
		...manifest,
		verification: {
			status: 'passed',
			electronSmoke: {
				status: 'passed',
				report: path.basename(smokeFilename),
				electron: smoke.electron,
				node: smoke.node,
				napi: Number(smoke.napi),
				sqlcipher: smoke.cipherVersion,
				cryptoProvider: smoke.cipherProvider,
				cryptoProviderVersion: smoke.providerVersion,
			},
			nativeDependencies,
		},
	};
}

const aggregate = {
	schemaVersion: 2,
	package: `${versions.packageName}@${versions.packageVersion}`,
	electron: versions.electronVersion,
	node: versions.nodeVersion,
	napi: versions.napiVersion,
	targets: versions.targets.map(verifyTarget),
};
fs.writeFileSync(output, `${JSON.stringify(aggregate, null, 2)}\n`);
