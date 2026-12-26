import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { loadWasm } from './wasm_transform.mjs';

const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.';
const names = ['', '.', '..', 'xn--', 'ab--cd', '_A.ETH', 'a_b', 'a..eth'];
let state = 0xbab1e;
function draw(bound) {
    state = (Math.imul(1664525, state) + 1013904223) >>> 0;
    return Math.floor((state / 0x100000000) * bound);
}
for (let i = 0; i < 8192; i++) {
    const length = draw(36) + 1;
    let name = '';
    for (let j = 0; j < length; j++) name += alphabet[draw(alphabet.length)];
    names.push(name);
}

// Keep the last name unterminated. Its final H must survive getLine at EOF.
names.push('A.ETH');
const oracle = spawnSync('lake', ['env', 'lean', '--run', 'AsciiOracle.lean'], {
    cwd: new URL('../formal/', import.meta.url),
    input: names.join('\n'),
    encoding: 'utf8',
});
if (oracle.error) throw oracle.error;
assert.equal(oracle.status, 0, oracle.stderr + oracle.stdout);
const expected = oracle.stdout.trimEnd().split('\n');
assert.equal(expected.length, names.length);
assert.equal(expected.at(-1), '+a.eth');

const { exports, transform } = await loadWasm(process.argv[2]);
const encoder = new TextEncoder();
assert.equal(exports.zens_init(), 0);
let rejected = 0;
for (const [i, name] of names.entries()) {
    const result = transform('zens_normalize_into', encoder.encode(name));
    if (typeof result === 'number') {
        assert.ok([-3, -6, -11].includes(result), `unexpected error ${result} for ${name}`);
        rejected++;
    }
    assert.equal(typeof result === 'number' ? '-' : '+' + result, expected[i], JSON.stringify(name));
}
exports.zens_deinit();
assert.ok(rejected > 0 && rejected < names.length);
console.log(`Lean/Zig ASCII differential: ${names.length} names, ${rejected} rejections`);
