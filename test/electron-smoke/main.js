'use strict';

const runAsNode = process.env.SQLCIPHER_TEST_RUN_AS_NODE === 'true';
const app = runAsNode ? null : require('electron').app;
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

async function run() {
	const Database = require('@notera/sqlcipher');
	const target = `${process.platform}-${process.arch}`;
	const PlatformDatabase = require(`@notera/sqlcipher/${target}`);
	assert.equal(typeof PlatformDatabase, 'function');
	const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'sqlcipher-electron-'));
	const databasePath = path.join(temp, 'encrypted.db');
	const backupPath = path.join(temp, 'backup.db');
	const marker = 'SQLCIPHER_SECRET_MARKER_42_9_3';
	const oldKey = 'correct horse battery staple';
	const newKey = 'new key after rekey';

	let database = new Database(databasePath);
	database.pragma(`key = '${oldKey}'`);
	const cipherVersion = database.pragma('cipher_version', { simple: true });
	const cipherProvider = database.pragma('cipher_provider', { simple: true });
	const providerVersion = database.pragma('cipher_provider_version', { simple: true });
	assert.match(cipherVersion, /^4\.17\.0/);
	assert.equal(cipherProvider, 'openssl');
	assert.match(providerVersion, /^OpenSSL 3\.5\.7/);

	database.exec('CREATE TABLE records(id INTEGER PRIMARY KEY, value TEXT NOT NULL)');
	const insert = database.prepare('INSERT INTO records(value) VALUES (?)');
	const transaction = database.transaction(values => values.forEach(value => insert.run(value)));
	transaction([marker, 'second row']);
	assert.equal(database.prepare('SELECT count(*) AS count FROM records').get().count, 2);
	assert.equal(database.prepare("SELECT json_extract('{\"ok\":true}', '$.ok') AS ok").get().ok, 1);
	database.exec('CREATE VIRTUAL TABLE search USING fts5(value)');
	database.prepare('INSERT INTO search(value) VALUES (?)').run('encrypted full text search');
	assert.equal(database.prepare("SELECT count(*) AS count FROM search WHERE search MATCH 'encrypted'").get().count, 1);
	assert.ok(database.serialize().length > 0);
	await assert.rejects(database.backup(backupPath), /backup is not supported with encrypted databases/i);
	database.close();
	if (fs.existsSync(backupPath)) fs.rmSync(backupPath, { force: true });

	let plainDatabase = new Database(':memory:');
	plainDatabase.exec('CREATE TABLE backup_test(value TEXT); INSERT INTO backup_test VALUES (\'ok\')');
	await plainDatabase.backup(backupPath);
	plainDatabase.close();
	plainDatabase = new Database(backupPath, { readonly: true });
	assert.equal(plainDatabase.prepare('SELECT value FROM backup_test').pluck().get(), 'ok');
	plainDatabase.close();
	fs.rmSync(backupPath, { force: true });

	const bytes = fs.readFileSync(databasePath);
	assert.notEqual(bytes.subarray(0, 16).toString('ascii'), 'SQLite format 3\u0000');
	assert.equal(bytes.includes(Buffer.from(marker)), false);

	database = new Database(databasePath);
	database.pragma("key = 'wrong key'");
	assert.throws(() => database.prepare('SELECT * FROM records').all(), /not a database|encrypted/i);
	database.close();

	database = new Database(databasePath);
	database.pragma(`key = '${oldKey}'`);
	assert.equal(database.prepare('SELECT value FROM records WHERE id = 1').get().value, marker);
	database.pragma(`rekey = '${newKey}'`);
	database.close();

	database = new Database(databasePath);
	database.pragma(`key = '${oldKey}'`);
	assert.throws(() => database.prepare('SELECT * FROM records').all(), /not a database|encrypted/i);
	database.close();

	database = new Database(databasePath);
	database.pragma(`key = '${newKey}'`);
	assert.equal(database.prepare('SELECT count(*) AS count FROM records').get().count, 2);
	database.close();

	const report = {
		ok: true,
		electron: process.versions.electron,
		node: process.versions.node,
		napi: process.versions.napi,
		platform: process.platform,
		arch: process.arch,
		cipherVersion,
		cipherProvider,
		providerVersion,
	};
	fs.writeFileSync(process.env.SQLCIPHER_TEST_REPORT, JSON.stringify(report, null, 2));
}

if (app) {
	app.whenReady().then(run).then(
		() => app.quit(),
		error => {
			console.error(error && error.stack || error);
			process.exitCode = 1;
			app.quit();
		},
	);
} else {
	run().catch(error => {
		console.error(error && error.stack || error);
		process.exitCode = 1;
	});
}
