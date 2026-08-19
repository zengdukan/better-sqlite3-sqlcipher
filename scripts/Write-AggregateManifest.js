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

const manifests = walk(artifactsRoot)
	.filter(filename => /^BUILD-MANIFEST-.+\.json$/.test(path.basename(filename)))
	.map(filename => JSON.parse(fs.readFileSync(filename, 'utf8').replace(/^\uFEFF/, '')));
const byTarget = new Map(manifests.map(manifest => [`${manifest.platform}-${manifest.arch}`, manifest]));
for (const target of versions.targets) {
	if (!byTarget.has(target)) throw new Error(`Missing build manifest for ${target}.`);
}
if (byTarget.size !== versions.targets.length) throw new Error('Unexpected target build manifest was supplied.');

const aggregate = {
	schemaVersion: 2,
	package: `${versions.packageName}@${versions.packageVersion}`,
	electron: versions.electronVersion,
	node: versions.nodeVersion,
	napi: versions.napiVersion,
	targets: versions.targets.map(target => byTarget.get(target)),
};
fs.writeFileSync(output, `${JSON.stringify(aggregate, null, 2)}\n`);
