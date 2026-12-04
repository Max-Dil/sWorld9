// tests/lib/luaser.js
const T_NIL = 1, T_FALSE = 2, T_TRUE = 3, T_I8 = 4, T_I16 = 5, T_I32 = 6, T_F64 = 7,
    T_I64 = 8, T_U64 = 9, T_STR = 10, T_ARR = 11, T_MAP = 12, T_MIX = 13, T_TYPED = 14, T_REF = 15;

const textDecoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
const textDecoderLoose = new TextDecoder("utf-8");

const utf8Encode = (s) => new TextEncoder().encode(s);

export const toPlain = (value) => {
    if (value instanceof Map) return Object.fromEntries(value);
    return value;
};

export function encode(value) {
    const buf = [];
    const putVarint = (v) => {
        while (v >= 128) {
            buf.push((v & 127) | 128);
            v >>>= 7;
        }
        buf.push(v);
    };
    const encNum = (v) => {
        if (Number.isInteger(v) && v >= -2147483648 && v <= 2147483647 && (v !== 0 || Object.is(v, 0))) {
            if (v >= -64 && v <= 63) buf.push(v + 192);
            else if (v >= -128 && v <= 127) {
                buf.push(T_I8, v & 255);
            } else if (v >= -32768 && v <= 32767) {
                buf.push(T_I16, v & 255, (v >> 8) & 255);
            } else {
                buf.push(T_I32, v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >>> 24) & 255);
            }
        } else {
            const view = new DataView(new ArrayBuffer(8));
            view.setFloat64(0, v, true);
            buf.push(T_F64);
            for (let i = 0; i < 8; i++) buf.push(view.getUint8(i));
        }
    };
    const encStr = (s) => {
        const bytes = utf8Encode(s);
        const n = bytes.length;
        if (n < 32) {
            buf.push(0x20 + n);
            for (const b of bytes) buf.push(b);
        } else {
            buf.push(T_STR);
            putVarint(n);
            for (const b of bytes) buf.push(b);
        }
    };
    const enc = (v, depth) => {
        if (depth > 128) throw new Error("luaser: превышена глубина вложенности");
        switch (typeof v) {
            case "number":
                encNum(v);
                return;
            case "string":
                encStr(v);
                return;
            case "boolean":
                buf.push(v ? T_TRUE : T_FALSE);
                return;
            case "undefined":
                buf.push(T_NIL);
                return;
            case "object":
                if (v === null) {
                    buf.push(T_NIL);
                    return;
                }
                if (Array.isArray(v)) {
                    buf.push(T_ARR);
                    putVarint(v.length);
                    for (const item of v) enc(item, depth + 1);
                    return;
                }
                if (v instanceof Map) {
                    buf.push(T_MAP);
                    putVarint(v.size);
                    for (const [k, item] of v) {
                        enc(k, depth + 1);
                        enc(item, depth + 1);
                    }
                    return;
                }
                buf.push(T_MAP);
                const keys = Object.keys(v);
                putVarint(keys.length);
                for (const k of keys) {
                    encStr(k);
                    enc(v[k], depth + 1);
                }
                return;
            case "bigint":
                encNum(Number(v));
                return;
            default:
                throw new Error(`luaser: тип '${typeof v}' не поддерживается`);
        }
    };
    buf.push(0xB1, 0x10);
    enc(value, 0);
    return new Uint8Array(buf);
}

export function decode(input) {
    let u8;
    if (input instanceof Uint8Array) u8 = input;
    else if (input instanceof ArrayBuffer) u8 = new Uint8Array(input);
    else throw new Error("luaser.decode: Uint8Array или ArrayBuffer ожидается");
    const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
    let pos = 0;
    let dict = null;
    const getVarint = () => {
        let b = u8[pos];
        if (b < 128) {
            pos += 1;
            return b;
        }
        let result = 0;
        let mul = 1;
        for (let i = 0; i < 5; i++) {
            if (pos >= u8.length) throw new Error("luaser: неожиданный конец данных");
            b = u8[pos++];
            result += (b & 127) * mul;
            if (b < 128) return result;
            mul *= 128;
        }
        throw new Error("luaser: повреждённый varint");
    };
    const readStr = (n) => {
        const start = pos;
        const end = start + n;
        if (end > u8.length) throw new Error("luaser: неожиданный конец данных");
        let s;
        try {
            s = textDecoder.decode(u8.subarray(start, end));
        } catch {
            s = textDecoderLoose.decode(u8.subarray(start, end));
        }
        pos = end;
        if (dict !== null && n >= 3 && n <= 64) dict.push(s);
        return s;
    };
    const dec = (depth) => {
        if (depth > 128) throw new Error("luaser: превышена глубина вложенности");
        const t = u8[pos++];
        if (t >= 0x80) return t - 192;
        if (t >= 0x20 && t < 0x40) return readStr(t - 0x20);
        switch (t) {
            case T_NIL:
                return null;
            case T_FALSE:
                return false;
            case T_TRUE:
                return true;
            case T_STR:
                return readStr(getVarint());
            case T_REF: {
                const id = getVarint();
                if (dict === null || id >= dict.length) throw new Error("luaser: некорректная ссылка на строку");
                return dict[id];
            }
            case T_I8:
                return view.getInt8(pos++);
            case T_I16: {
                const v = view.getInt16(pos, true);
                pos += 2;
                return v;
            }
            case T_I32: {
                const v = view.getInt32(pos, true);
                pos += 4;
                return v;
            }
            case T_F64: {
                const v = view.getFloat64(pos, true);
                pos += 8;
                return v;
            }
            case T_I64: {
                const v = view.getBigInt64(pos, true);
                pos += 8;
                const asNum = Number(v);
                return Number.isSafeInteger(asNum) ? asNum : v;
            }
            case T_U64: {
                const v = view.getBigUint64(pos, true);
                pos += 8;
                const asNum = Number(v);
                return Number.isSafeInteger(asNum) ? asNum : v;
            }
            case T_ARR: {
                const n = getVarint();
                const arr = new Array(n);
                for (let i = 0; i < n; i++) arr[i] = dec(depth + 1);
                return arr;
            }
            case T_MAP: {
                const n = getVarint();
                let obj = {};
                let map = null;
                for (let i = 0; i < n; i++) {
                    const k = dec(depth + 1);
                    const v = dec(depth + 1);
                    if (map !== null) map.set(k, v);
                    else if (typeof k === "string") obj[k] = v;
                    else {
                        map = new Map(Object.entries(obj));
                        map.set(k, v);
                        obj = null;
                    }
                }
                return map !== null ? map : obj;
            }
            case T_MIX: {
                const n = getVarint();
                const h = getVarint();
                const map = new Map();
                for (let i = 0; i < n; i++) {
                    const v = dec(depth + 1);
                    if (v !== null) map.set(i + 1, v);
                }
                for (let i = 0; i < h; i++) {
                    const k = dec(depth + 1);
                    const v = dec(depth + 1);
                    map.set(k, v);
                }
                return map;
            }
            case T_TYPED: {
                const kind = u8[pos++];
                const sizes = [1, 1, 2, 2, 4, 4, 4, 8, 8, 8];
                const size = sizes[kind];
                if (size === undefined) throw new Error("luaser: неизвестный тип массива");
                const count = getVarint();
                const total = count * size;
                if (pos + total > u8.length) throw new Error("luaser: неожиданный конец данных");
                const slice = u8.slice(pos, pos + total);
                pos += total;
                return slice;
            }
            default:
                throw new Error(`luaser: неизвестный тег 0x${t.toString(16)} (смещение ${pos - 1})`);
        }
    };
    if (u8.length < 3 || u8[0] !== 0xB1) throw new Error("luaser: некорректная сигнатура данных");
    const version = u8[1] >> 4;
    if (version !== 1) throw new Error(`luaser: неподдерживаемая версия формата ${version}`);
    dict = (u8[1] & 1) === 1 ? [] : null;
    pos = 2;
    const value = dec(0);
    if (pos !== u8.length) throw new Error(`luaser: лишние данные в конце (${u8.length - pos} байт)`);
    return value;
}