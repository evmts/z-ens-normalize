import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

// Preserve every returned code point and fail on malformed UTF-8. A forgiving
// decoder could erase an unexpected BOM or substitute U+FFFD in the oracle.
const decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });
export function decodeResult(bytes) {
    return decoder.decode(bytes);
}

export async function loadWasm(path) {
    const { instance: { exports } } = await WebAssembly.instantiate(await readFile(path));

    function transform(fn, bytes) {
        const input = exports.zens_alloc(bytes.length + 1);
        const result = exports.zens_alloc(12);
        assert.ok(input && result);
        const buffer = new Uint8Array(exports.memory.buffer, input, bytes.length + 1);
        buffer.set(bytes);
        buffer[bytes.length] = 0;

        try {
            exports[fn](result, input, bytes.length);
            const view = new DataView(exports.memory.buffer, result, 12);
            const pointer = view.getUint32(0, true);
            const length = view.getUint32(4, true);
            const code = view.getInt32(8, true);
            if (code !== 0) {
                assert.equal(pointer, 0);
                assert.equal(length, 0);
                return code;
            }
            return decodeResult(new Uint8Array(exports.memory.buffer, pointer, length));
        } finally {
            exports.zens_free_result(result);
            exports.zens_dealloc(result, 12);
            exports.zens_dealloc(input, bytes.length + 1);
        }
    }
    return { exports, transform };
}
