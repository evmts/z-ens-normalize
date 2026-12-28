import assert from 'node:assert/strict';
import { decodeResult, loadWasm } from './wasm_transform.mjs';

assert.throws(() => decodeResult(Uint8Array.of(0xe2, 0x82)), TypeError);
assert.equal(decodeResult(Uint8Array.of(0xef, 0xbb, 0xbf, 0x41)), '\ufeffA');
assert.equal(decodeResult(Uint8Array.of(0xef, 0xbf, 0xbd)), '\ufffd');

const encoder = new TextEncoder();
// loadWasm supplies no imports, so a module that needs a host function fails here.
for (const path of process.argv.slice(2)) {
    const { exports, transform } = await loadWasm(path);
    assert.equal(exports.zens_init(), 0);
    assert.equal(transform('zens_normalize_into', encoder.encode('Nick.ETH')), 'nick.eth');
    assert.equal(transform('zens_beautify_into', encoder.encode('🏴‍☠.eth')), '🏴‍☠️.eth');
    assert.equal(transform('zens_beautify_into', encoder.encode('ξ.eth')), 'Ξ.eth');
    assert.equal(transform('zens_beautify_into', encoder.encode('αβγδξ.eth')), 'αβγδξ.eth');
    assert.equal(transform('zens_normalize_into', encoder.encode('')), '');
    assert.equal(transform('zens_normalize_into', encoder.encode('a..eth')), -11);
    assert.equal(transform('zens_normalize_into', encoder.encode('ab--test.eth')), -3);
    assert.equal(transform('zens_normalize_into', encoder.encode('sсоре.eth')), -4);
    assert.equal(transform('zens_normalize_into', encoder.encode('αβγ.eth')), -5);
    assert.equal(transform('zens_normalize_into', Uint8Array.of(0xe2, 0x82)), -2);
    exports.zens_deinit();
}
