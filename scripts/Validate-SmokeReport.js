'use strict';

const fs = require('node:fs');

if (process.argv.length !== 5) {
	throw new Error('Usage: node Validate-SmokeReport.js <versions.json> <target> <report>');
}

const [versionsPath, target, reportPath] = process.argv.slice(2);
const versions = JSON.parse(fs.readFileSync(versionsPath, 'utf8').replace(/^\uFEFF/, ''));
const report = JSON.parse(fs.readFileSync(reportPath, 'utf8').replace(/^\uFEFF/, ''));
const [platform, arch] = target.split('-');

const expected = {
	ok: true,
	electron: versions.electronVersion,
	node: versions.nodeVersion,
	napi: String(versions.napiVersion),
	platform,
	arch,
	cipherProvider: 'openssl',
};
for (const [key, value] of Object.entries(expected)) {
	if (report[key] !== value) throw new Error(`Unexpected ${key}: expected ${value}, got ${report[key]}`);
}
if (!String(report.cipherVersion).startsWith(versions.sqlcipherVersion)) throw new Error('Unexpected SQLCipher version.');
if (!String(report.providerVersion).startsWith(`OpenSSL ${versions.opensslVersion}`)) throw new Error('Unexpected OpenSSL version.');
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
