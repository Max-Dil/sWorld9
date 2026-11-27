// client/js/game/luaser.js
'use strict';

if (new Uint8Array(new Uint16Array([1]).buffer)[0] !== 1) {
    throw new Error('luaser: little-endian platform required');
}

var T_NIL = 1, T_FALSE = 2, T_TRUE = 3, T_I8 = 4, T_I16 = 5, T_I32 = 6, T_F64 = 7,
    T_I64 = 8, T_U64 = 9, T_STR = 10, T_ARR = 11, T_MAP = 12, T_MIX = 13,
    T_TYPED = 14, T_REF = 15;

var HAS_BIG = typeof BigInt === 'function';
var KSIZE = [1, 1, 2, 2, 4, 4, 4, 8, 8, 8];
var CTORS = [Uint8Array, Int8Array, Uint16Array, Int16Array, Uint32Array, Int32Array,
    Float32Array, Float64Array,
    typeof BigInt64Array !== 'undefined' ? BigInt64Array : null,
    typeof BigUint64Array !== 'undefined' ? BigUint64Array : null];
var KIND_BY_TAG = {
    '[object Uint8Array]': 0, '[object Uint8ClampedArray]': 0, '[object Int8Array]': 1,
    '[object Uint16Array]': 2, '[object Int16Array]': 3, '[object Uint32Array]': 4,
    '[object Int32Array]': 5, '[object Float32Array]': 6, '[object Float64Array]': 7,
    '[object BigInt64Array]': 8, '[object BigUint64Array]': 9
};
var objToString = Object.prototype.toString;

var BIG_MAXSAFE = HAS_BIG ? BigInt(9007199254740992) : 0;
var BIG_MINSAFE = HAS_BIG ? -BigInt(9007199254740992) : 0;
var BIG_I64_MIN = HAS_BIG ? -(BigInt(2) << BigInt(62)) : 0;
var BIG_I64_MAX = HAS_BIG ? (BigInt(2) << BigInt(62)) - BigInt(1) : 0;
var BIG_U64_MAX = HAS_BIG ? (BigInt(2) << BigInt(63)) - BigInt(1) : 0;
var BIG_ZERO = HAS_BIG ? BigInt(0) : 0;

var textEncoder = new TextEncoder();
var textDecoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true });
var textDecoderLoose = new TextDecoder('utf-8');

function eof() { return new Error('luaser: unexpected end of data'); }

function create(options) {
    var o = options || {};
    var useDict = o.dict !== false;
    var maxDepth = o.maxDepth || 256;
    var mapsMode = o.maps || 'auto';

    var cap = o.bufferSize || 65536;
    if (cap < 64) cap = 64;
    var buf = new Uint8Array(cap);
    var dv = new DataView(buf.buffer);
    var pos = 0;
    var seen = null;
    var nseen = 0;

    function grow(need) {
        var ncap = cap * 2;
        while (ncap < need) ncap *= 2;
        var nb = new Uint8Array(ncap);
        nb.set(buf.subarray(0, pos));
        buf = nb; dv = new DataView(nb.buffer); cap = ncap;
    }

    function putVarint(v) {
        while (v >= 128) { buf[pos++] = (v & 127) | 128; v >>>= 7; }
        buf[pos++] = v;
    }

    function encNum(v) {
        if (pos + 9 > cap) grow(pos + 9);
        if ((v | 0) === v && (v !== 0 || 1 / v > 0)) {
            if (v >= -64 && v <= 63) buf[pos++] = v + 192;
            else if (v >= -128 && v <= 127) { buf[pos] = T_I8; buf[pos + 1] = v & 255; pos += 2; }
            else if (v >= -32768 && v <= 32767) { buf[pos] = T_I16; dv.setInt16(pos + 1, v, true); pos += 3; }
            else { buf[pos] = T_I32; dv.setInt32(pos + 1, v, true); pos += 5; }
        } else {
            buf[pos] = T_F64; dv.setFloat64(pos + 1, v, true); pos += 9;
        }
    }

    function encStrLong(s) {
        var len = s.length;
        var room = 6 + len * 3;
        if (pos + room > cap) grow(pos + room);
        var at = pos + 6;
        var n = textEncoder.encodeInto(s, buf.subarray(at, at + len * 3)).written;
        var h;
        buf[pos] = T_STR;
        var q = pos + 1, v = n;
        while (v >= 128) { buf[q++] = (v & 127) | 128; v >>>= 7; }
        buf[q++] = v;
        h = q - pos;
        if (h !== 6) buf.copyWithin(pos + h, at, at + n);
        pos += h + n;
        return n;
    }

    function encStr(s) {
        var len = s.length, n;
        if (seen !== null && len <= 64) {
            var id = seen.get(s);
            if (id !== undefined) {
                if (pos + 6 > cap) grow(pos + 6);
                buf[pos++] = T_REF;
                putVarint(id);
                return;
            }
        }
        if (len < 32) {
            if (pos + 2 + len * 3 > cap) grow(pos + 2 + len * 3);
            var start = pos, p = start + 1, c, c2;
            for (var i = 0; i < len; i++) {
                c = s.charCodeAt(i);
                if (c < 0x80) buf[p++] = c;
                else if (c < 0x800) { buf[p++] = 0xC0 | (c >> 6); buf[p++] = 0x80 | (c & 63); }
                else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < len &&
                    (c2 = s.charCodeAt(i + 1)) >= 0xDC00 && c2 <= 0xDFFF) {
                    var cp = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
                    i++;
                    buf[p++] = 0xF0 | (cp >> 18); buf[p++] = 0x80 | ((cp >> 12) & 63);
                    buf[p++] = 0x80 | ((cp >> 6) & 63); buf[p++] = 0x80 | (cp & 63);
                } else {
                    if (c >= 0xD800 && c <= 0xDFFF) c = 0xFFFD;
                    buf[p++] = 0xE0 | (c >> 12); buf[p++] = 0x80 | ((c >> 6) & 63); buf[p++] = 0x80 | (c & 63);
                }
            }
            n = p - start - 1;
            if (n < 32) { buf[start] = 0x20 + n; pos = p; }
            else {
                buf.copyWithin(start + 2, start + 1, start + 1 + n);
                buf[start] = T_STR; buf[start + 1] = n; pos = start + 2 + n;
            }
        } else {
            n = encStrLong(s);
        }
        if (seen !== null && n >= 3 && n <= 64) seen.set(s, nseen++);
    }

    function encBig(v) {
        if (v >= BIG_MINSAFE && v <= BIG_MAXSAFE) return encNum(Number(v));
        if (pos + 9 > cap) grow(pos + 9);
        if (v >= BIG_I64_MIN && v <= BIG_I64_MAX) {
            buf[pos] = T_I64; dv.setBigInt64(pos + 1, v, true);
        } else if (v >= BIG_ZERO && v <= BIG_U64_MAX) {
            buf[pos] = T_U64; dv.setBigUint64(pos + 1, v, true);
        } else throw new RangeError('luaser: bigint out of int64/uint64 range');
        pos += 9;
    }

    function encTyped(kind, src) {
        var bytes = src.byteLength;
        if (pos + bytes + 12 > cap) grow(pos + bytes + 12);
        buf[pos++] = T_TYPED; buf[pos++] = kind;
        putVarint(bytes / KSIZE[kind]);
        buf.set(src, pos);
        pos += bytes;
    }

    function encObj(v, d) {
        if (d > maxDepth) {
            throw new RangeError('luaser: maximum nesting depth ' + maxDepth + ' exceeded (circular reference?)');
        }
        d++;
        var i, n, x;
        if (Array.isArray(v)) {
            n = v.length;
            if (pos + 6 > cap) grow(pos + 6);
            buf[pos++] = T_ARR; putVarint(n);
            for (i = 0; i < n; i++) {
                x = v[i];
                switch (typeof x) {
                    case 'number': encNum(x); break;
                    case 'string': encStr(x); break;
                    default: enc(x, d);
                }
            }
            return;
        }
        var proto = Object.getPrototypeOf(v);
        if (proto === Object.prototype || proto === null) {
            var keys = Object.keys(v);
            n = keys.length;
            if (pos + 6 > cap) grow(pos + 6);
            buf[pos++] = T_MAP; putVarint(n);
            for (i = 0; i < n; i++) {
                var k = keys[i];
                encStr(k);
                x = v[k];
                switch (typeof x) {
                    case 'number': encNum(x); break;
                    case 'string': encStr(x); break;
                    default: enc(x, d);
                }
            }
            return;
        }
        if (ArrayBuffer.isView(v)) {
            var kind = KIND_BY_TAG[objToString.call(v)];
            if (kind === undefined) kind = 0;
            return encTyped(kind, new Uint8Array(v.buffer, v.byteOffset, v.byteLength));
        }
        if (v instanceof ArrayBuffer) return encTyped(0, new Uint8Array(v));
        if (v instanceof Map) {
            if (pos + 6 > cap) grow(pos + 6);
            buf[pos++] = T_MAP; putVarint(v.size);
            v.forEach(function (val, key) { enc(key, d); enc(val, d); });
            return;
        }
        if (v instanceof Set) {
            if (pos + 6 > cap) grow(pos + 6);
            buf[pos++] = T_ARR; putVarint(v.size);
            v.forEach(function (val) { enc(val, d); });
            return;
        }
        if (v instanceof Date) return encNum(v.getTime());
        var ks = Object.keys(v);
        n = ks.length;
        if (pos + 6 > cap) grow(pos + 6);
        buf[pos++] = T_MAP; putVarint(n);
        for (i = 0; i < n; i++) { encStr(ks[i]); enc(v[ks[i]], d); }
    }

    function enc(v, d) {
        switch (typeof v) {
            case 'number': return encNum(v);
            case 'string': return encStr(v);
            case 'object':
                if (v === null) { if (pos + 1 > cap) grow(pos + 1); buf[pos++] = T_NIL; return; }
                return encObj(v, d);
            case 'boolean':
                if (pos + 1 > cap) grow(pos + 1);
                buf[pos++] = v ? T_TRUE : T_FALSE; return;
            case 'undefined':
                if (pos + 1 > cap) grow(pos + 1);
                buf[pos++] = T_NIL; return;
            case 'bigint': return encBig(v);
            default: throw new TypeError("luaser: type '" + typeof v + "' not supported");
        }
    }

    function begin() {
        buf[0] = 0xB1; buf[1] = 0x10 | (useDict ? 1 : 0);
        pos = 2;
        seen = useDict ? new Map() : null; nseen = 0;
    }

    function encodeView(v) {
        begin(); enc(v, 0); seen = null;
        return buf.subarray(0, pos);
    }

    function encode(v) {
        begin(); enc(v, 0); seen = null;
        return buf.slice(0, pos);
    }

    var u8 = null, rdv = null, rp = 0, end = 0, dict = null;

    function getVarint() {
        var b = u8[rp];
        if (b < 128) { rp++; return b; }
        var r = 0, mul = 1;
        for (var i = 0; i < 5; i++) {
            if (rp >= end) throw eof();
            b = u8[rp++];
            r += (b & 127) * mul;
            if (b < 128) return r;
            mul *= 128;
        }
        throw new Error('luaser: corrupted varint');
    }

    function slowStr(start, n) {
        try { return textDecoder.decode(u8.subarray(start, start + n)); }
        catch (e) { return textDecoderLoose.decode(u8.subarray(start, start + n)); }
    }

    function readStr(n) {
        var start = rp, e = start + n;
        if (e > end) throw eof();
        var s;
        if (n < 32) {
            var i = start;
            while (i < e && u8[i] < 128) i++;
            s = i === e ? String.fromCharCode.apply(null, u8.subarray(start, e)) : slowStr(start, n);
        } else {
            s = slowStr(start, n);
        }
        rp = e;
        if (dict !== null && n >= 3 && n <= 64) dict.push(s);
        return s;
    }

    function decTyped() {
        var kind = u8[rp++];
        var sz = KSIZE[kind];
        if (sz === undefined) throw new Error('luaser: unknown array type ' + kind);
        var n = getVarint();
        var bytes = n * sz;
        if (bytes > end - rp) throw eof();
        var Ctor = CTORS[kind];
        if (Ctor === null) throw new Error('luaser: BigInt arrays are not supported in this environment');
        var out = new Ctor(n);
        new Uint8Array(out.buffer).set(u8.subarray(rp, rp + bytes));
        rp += bytes;
        return out;
    }

    function dec(d) {
        var t = u8[rp++];
        if (t >= 0x80) return t - 192;
        if (t >= 0x20 && t < 0x40) return readStr(t - 0x20);
        var n, i, v, k;
        switch (t) {
            case T_STR: return readStr(getVarint());
            case T_REF:
                n = getVarint();
                if (dict === null || n >= dict.length) throw new Error('luaser: invalid string reference');
                return dict[n];
            case T_ARR: {
                n = getVarint();
                if (n > end - rp) throw new Error('luaser: corrupted array length');
                if (d > maxDepth) throw new RangeError('luaser: nesting depth exceeded');
                d++;
                var a = new Array(n);
                for (i = 0; i < n; i++) a[i] = dec(d);
                return a;
            }
            case T_MAP: {
                n = getVarint();
                if (n * 2 > end - rp) throw new Error('luaser: corrupted dictionary length');
                if (d > maxDepth) throw new RangeError('luaser: nesting depth exceeded');
                d++;
                var obj = mapsMode === 'map' ? null : {}, map = mapsMode === 'map' ? new Map() : null;
                for (i = 0; i < n; i++) {
                    k = dec(d); v = dec(d);
                    if (map !== null) map.set(k, v);
                    else if (typeof k === 'string') {
                        if (k === '__proto__') {
                            Object.defineProperty(obj, k, { value: v, enumerable: true, writable: true, configurable: true });
                        } else obj[k] = v;
                    } else {
                        map = new Map();
                        for (var kk in obj) map.set(kk, obj[kk]);
                        map.set(k, v);
                        obj = null;
                    }
                }
                return map !== null ? map : obj;
            }
            case T_MIX: {
                n = getVarint();
                var h = getVarint();
                if (n + h * 2 > end - rp) throw new Error('luaser: corrupted table lengths');
                if (d > maxDepth) throw new RangeError('luaser: nesting depth exceeded');
                d++;
                var m = new Map();
                for (i = 0; i < n; i++) { v = dec(d); if (v !== null) m.set(i + 1, v); }
                for (i = 0; i < h; i++) { k = dec(d); v = dec(d); m.set(k, v); }
                return m;
            }
            case T_I8: return rdv.getInt8(rp++);
            case T_I16: v = rdv.getInt16(rp, true); rp += 2; return v;
            case T_I32: v = rdv.getInt32(rp, true); rp += 4; return v;
            case T_F64: v = rdv.getFloat64(rp, true); rp += 8; return v;
            case T_NIL: return null;
            case T_FALSE: return false;
            case T_TRUE: return true;
            case T_I64:
                if (!HAS_BIG) throw new Error('luaser: int64 requires BigInt');
                v = rdv.getBigInt64(rp, true); rp += 8;
                return (v >= BIG_MINSAFE && v <= BIG_MAXSAFE) ? Number(v) : v;
            case T_U64:
                if (!HAS_BIG) throw new Error('luaser: uint64 requires BigInt');
                v = rdv.getBigUint64(rp, true); rp += 8;
                return v <= BIG_MAXSAFE ? Number(v) : v;
            case T_TYPED: return decTyped();
            default:
                if (t === undefined) throw eof();
                throw new Error('luaser: unknown tag 0x' + t.toString(16) + ' (offset ' + (rp - 1) + ')');
        }
    }

    function decode(input) {
        if (input instanceof ArrayBuffer) u8 = new Uint8Array(input);
        else if (ArrayBuffer.isView(input)) u8 = new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
        else throw new TypeError('luaser.decode: Uint8Array or ArrayBuffer expected');
        rdv = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
        end = u8.length;
        try {
            if (end < 3 || u8[0] !== 0xB1) throw new Error('luaser: invalid data signature');
            var ver = u8[1] >> 4;
            if (ver !== 1) throw new Error('luaser: unsupported format version ' + ver);
            dict = (u8[1] & 1) ? [] : null;
            rp = 2;
            var v = dec(0);
            if (rp !== end) throw new Error('luaser: trailing data at the end (' + (end - rp) + ' bytes)');
            return v;
        } catch (e) {
            if (e instanceof RangeError && /bounds|offset/i.test(e.message)) throw eof();
            throw e;
        } finally {
            u8 = rdv = dict = null;
        }
    }

    return { encode: encode, encodeView: encodeView, decode: decode };
}

var def = create();

export default {
    VERSION: 1,
    create: create,
    encode: def.encode,
    encodeView: def.encodeView,
    decode: def.decode
};