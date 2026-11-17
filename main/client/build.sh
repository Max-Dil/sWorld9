#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$SCRIPT_DIR"
OUT_DIR="$SCRIPT_DIR/release"

if ! command -v node >/dev/null 2>&1; then
    echo "build: node не найден в PATH" >&2
    exit 1
fi

TMP_JS="$(mktemp "${TMPDIR:-/tmp}/sworld-client-build-XXXXXX.js")"

trap 'rm -f "$TMP_JS"' EXIT

cat > "$TMP_JS" <<'BUILD_EOF'
const fs = require("fs");
const path = require("path");
const os = require("os");
const { spawnSync } = require("child_process");

const SRC_DIR = process.argv[2];
const OUT_DIR = process.argv[3];
const TMP_OUT = OUT_DIR + ".tmp";

const log = (message) => process.stdout.write("build: " + message + "\n");
const fail = (message) => {
    try { fs.rmSync(TMP_OUT, { recursive: true, force: true }); } catch (e) {}
    process.stderr.write("build: ошибка: " + message + "\n");
    process.exit(1);
};

if (!SRC_DIR || !OUT_DIR) fail("использование: build.sh <src> <out>");
if (!fs.existsSync(SRC_DIR) || !fs.statSync(SRC_DIR).isDirectory()) fail("исходная папка не найдена: " + SRC_DIR);
if (!fs.existsSync(path.join(SRC_DIR, "index.html"))) fail("index.html не найден в: " + SRC_DIR);

const isWs = (c) => c === " " || c === "\t" || c === "\r" || c === "\n" || c === "\f" || c === "\v" || c === "\u00a0" || c === "\ufeff";
const isDigit = (c) => c >= "0" && c <= "9";
const isWordStart = (c) => /[A-Za-z_$]/.test(c) || (c !== undefined && c.charCodeAt(0) > 127);
const isWordChar = (c) => /[A-Za-z0-9_$]/.test(c) || (c !== undefined && c.charCodeAt(0) > 127);
const isWordish = (c) => /[A-Za-z0-9_$#]/.test(c) || (c !== undefined && c.charCodeAt(0) > 127);

const scanString = (s, i, quote) => {
    let j = i + 1;
    while (j < s.length) {
        const c = s[j];
        if (c === "\\") { j += 2; continue; }
        if (c === quote) return j + 1;
        if (c === "\n") throw new Error("незакрытая строка");
        j++;
    }
    throw new Error("незакрытая строка");
};

const scanTemplateExpr = (s, i) => {
    let depth = 1;
    while (i < s.length) {
        const c = s[i];
        if (c === "/" && s[i + 1] === "/") {
            const e = s.indexOf("\n", i);
            if (e === -1) throw new Error("незакрытый комментарий");
            i = e;
            continue;
        }
        if (c === "/" && s[i + 1] === "*") {
            const e = s.indexOf("*/", i + 2);
            if (e === -1) throw new Error("незакрытый комментарий");
            i = e + 2;
            continue;
        }
        if (c === '"' || c === "'") { i = scanString(s, i, c); continue; }
        if (c === "`") { i = scanTemplate(s, i); continue; }
        if (c === "{") { depth++; i++; continue; }
        if (c === "}") {
            depth--;
            if (depth === 0) return i + 1;
            i++;
            continue;
        }
        i++;
    }
    throw new Error("незакрытое выражение шаблона");
};

const scanTemplate = (s, i) => {
    let j = i + 1;
    while (j < s.length) {
        const c = s[j];
        if (c === "\\") { j += 2; continue; }
        if (c === "`") return j + 1;
        if (c === "$" && s[j + 1] === "{") { j = scanTemplateExpr(s, j + 2); continue; }
        j++;
    }
    throw new Error("незакрытый шаблон");
};

const scanRegex = (s, i) => {
    let j = i + 1;
    let inClass = false;
    while (j < s.length) {
        const c = s[j];
        if (c === "\\") { j += 2; continue; }
        if (c === "[") { inClass = true; j++; continue; }
        if (c === "]") { inClass = false; j++; continue; }
        if (c === "/" && !inClass) {
            j++;
            while (j < s.length && isWordChar(s[j])) j++;
            return j;
        }
        if (c === "\n") throw new Error("незакрытый regex");
        j++;
    }
    throw new Error("незакрытый regex");
};

const NON_END_WORDS = new Set(["let", "const", "var", "function", "class", "if", "else", "for", "while", "do", "switch", "case", "default", "try", "catch", "finally", "typeof", "new", "delete", "void", "in", "of", "instanceof", "async", "await", "export", "import", "extends"]);
const NON_START_WORDS = new Set(["else", "catch", "finally", "instanceof", "in", "of"]);
const REGEX_KEYWORDS = new Set(["return", "typeof", "instanceof", "in", "of", "new", "delete", "void", "throw", "case", "do", "else", "yield", "await"]);
const VALUE_PUNCT = new Set([")", "]", "}", "++", "--"]);
const START_PUNCT = new Set(["(", "[", "!", "~", "++", "--"]);
const MERGE_PAIRS = new Set(["++", "--", "&&", "||", "??", "?.", "==", "=>", "<=", "<<", ">=", ">>", "!=", "**", "//", "/*", "*/", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "**=", "&&=", "||=", "??=", "===", "!==", "<<=", ">>=", ">>>="]);

const minifyJs = (src) => {
    const tokens = [];
    let nl = false;
    let space = false;
    let i = 0;
    const n = src.length;
    const push = (type, value) => {
        tokens.push({ type, value, nl, hadSpace: space || nl });
        nl = false;
        space = false;
    };
    while (i < n) {
        const c = src[i];
        if (isWs(c)) {
            if (c === "\n") nl = true;
            space = true;
            i++;
            continue;
        }
        if (c === "/" && src[i + 1] === "/") {
            const j = src.indexOf("\n", i);
            i = j === -1 ? n : j;
            continue;
        }
        if (c === "/" && src[i + 1] === "*") {
            const j = src.indexOf("*/", i + 2);
            if (j === -1) throw new Error("незакрытый комментарий");
            if (src.slice(i, j + 2).indexOf("\n") !== -1) nl = true;
            space = true;
            i = j + 2;
            continue;
        }
        if (c === '"' || c === "'") {
            const j = scanString(src, i, c);
            push("str", src.slice(i, j));
            i = j;
            continue;
        }
        if (c === "`") {
            const j = scanTemplate(src, i);
            push("str", src.slice(i, j));
            i = j;
            continue;
        }
        if (c === "/" && regexAllowed(tokens)) {
            const j = scanRegex(src, i);
            push("regex", src.slice(i, j));
            i = j;
            continue;
        }
        if (c === "#" && isWordChar(src[i + 1])) {
            let j = i + 1;
            while (j < n && isWordChar(src[j])) j++;
            push("word", src.slice(i, j));
            i = j;
            continue;
        }
        if (isDigit(c) || (c === "." && isDigit(src[i + 1]))) {
            let j = i;
            if (c === "0" && /[xXbBoO]/.test(src[i + 1] || "")) {
                j = i + 2;
                while (j < n && /[0-9a-fA-F_]/.test(src[j])) j++;
            } else {
                while (j < n && (isDigit(src[j]) || src[j] === "_" || src[j] === ".")) j++;
                if (src[j] === "e" || src[j] === "E") {
                    let k = j + 1;
                    if (src[k] === "+" || src[k] === "-") k++;
                    if (isDigit(src[k])) {
                        j = k;
                        while (j < n && (isDigit(src[j]) || src[j] === "_")) j++;
                    }
                }
            }
            if (src[j] === "n") j++;
            push("num", src.slice(i, j));
            i = j;
            continue;
        }
        if ((c === "+" || c === "-") && src[i + 1] === c) {
            push("punct", c + c);
            i += 2;
            continue;
        }
        if (isWordStart(c)) {
            let j = i + 1;
            while (j < n && isWordChar(src[j])) j++;
            push("word", src.slice(i, j));
            i = j;
            continue;
        }
        push("punct", c);
        i++;
    }
    return emitJs(tokens);
};

const regexAllowed = (tokens) => {
    const t = tokens[tokens.length - 1];
    if (!t) return true;
    if (t.type === "word") return REGEX_KEYWORDS.has(t.value);
    if (t.type === "punct") return t.value !== ")" && t.value !== "]" && t.value !== "}";
    return false;
};

const canEnd = (t) => {
    if (t.type === "num") return t.value[t.value.length - 1] !== ".";
    if (t.type === "word") return !NON_END_WORDS.has(t.value);
    if (t.type === "punct") return VALUE_PUNCT.has(t.value);
    return true;
};

const canStart = (t) => {
    if (t.type === "word") return !NON_START_WORDS.has(t.value);
    if (t.type === "punct") return START_PUNCT.has(t.value);
    return true;
};

const needsSpace = (prev, cur) => {
    const a = prev.value[prev.value.length - 1];
    const b = cur.value[0];
    if (isWordish(a) && isWordish(b)) return true;
    return MERGE_PAIRS.has(a + b);
};

const emitJs = (tokens) => {
    let out = "";
    for (let i = 0; i < tokens.length; i++) {
        const cur = tokens[i];
        if (i > 0) {
            const prev = tokens[i - 1];
            if (cur.nl && canEnd(prev) && canStart(cur)) out += "\n";
            else if ((cur.hadSpace || cur.nl) && needsSpace(prev, cur)) out += " ";
        }
        out += cur.value;
    }
    return out;
};

const CSS_DROP_BEFORE = new Set(["{", "}", ";", ",", ")", "]", ">", "!", "="]);
const CSS_DROP_AFTER = new Set(["{", "}", ";", ",", "(", "[", ":", ">", "="]);

const minifyCss = (src) => {
    let out = "";
    let pending = false;
    let last = "\u0000";
    let colonActive = false;
    const n = src.length;
    const flush = (c) => {
        if (!pending) return;
        pending = false;
        if (out === "") return;
        if (CSS_DROP_BEFORE.has(c) || CSS_DROP_AFTER.has(last)) return;
        out += " ";
    };
    let i = 0;
    while (i < n) {
        const c = src[i];
        if (isWs(c)) {
            pending = true;
            i++;
            continue;
        }
        if (c === "/" && src[i + 1] === "*") {
            const j = src.indexOf("*/", i + 2);
            if (j === -1) throw new Error("незакрытый комментарий");
            pending = true;
            i = j + 2;
            continue;
        }
        if (c === '"' || c === "'") {
            flush(c);
            const j = scanString(src, i, c);
            out += src.slice(i, j);
            i = j;
            last = "\u0000";
            continue;
        }
        if ((c === "u" || c === "U") && /^url\(/i.test(src.slice(i, i + 4)) && (i === 0 || !isWordChar(src[i - 1]))) {
            flush(c);
            const open = i + 3;
            let j = open + 1;
            out += src.slice(i, j);
            if (src[j] === '"' || src[j] === "'") {
                const k = scanString(src, j, src[j]);
                out += src.slice(j, k);
                j = k;
            } else {
                const start = j;
                while (j < n && src[j] !== ")") {
                    if (src[j] === "\\") j++;
                    j++;
                }
                out += src.slice(start, j);
            }
            if (src[j] !== ")") throw new Error("незакрытый url(");
            out += ")";
            i = j + 1;
            last = ")";
            continue;
        }
        if (c === ";") {
            flush(c);
            if (!out.endsWith(";")) out += ";";
            last = ";";
            i++;
            continue;
        }
        if (c === "}") {
            flush(c);
            while (out.endsWith(";")) out = out.slice(0, -1);
            out += "}";
            last = "}";
            colonActive = false;
            i++;
            continue;
        }
        if (c === ":") {
            flush(c);
            colonActive = !pending && isWordish(last) && last !== ":";
            out += ":";
            last = colonActive ? ":" : "\u0000";
            i++;
            continue;
        }
        flush(c);
        out += c;
        last = c;
        if (c === "{" || c === ";" || c === "}") colonActive = false;
        i++;
    }
    return out;
};

const HTML_PRESERVE = new Set(["script", "style", "pre", "textarea"]);
const HTML_BLOCK = new Set(["!doctype", "html", "head", "body", "title", "meta", "link", "base", "script", "style", "noscript", "template", "div", "main", "header", "footer", "nav", "section", "article", "aside", "ul", "ol", "li", "dl", "dt", "dd", "table", "thead", "tbody", "tfoot", "tr", "td", "th", "form", "fieldset", "legend", "select", "optgroup", "option", "h1", "h2", "h3", "h4", "h5", "h6", "p", "hr", "br", "pre", "textarea", "dialog", "details", "summary", "figure", "figcaption", "address", "blockquote"]);

const scanHtmlTag = (src, i) => {
    let j = i + 1;
    let quote = null;
    while (j < src.length) {
        const c = src[j];
        if (quote) {
            if (c === quote) quote = null;
        } else if (c === '"' || c === "'") {
            quote = c;
        } else if (c === ">") {
            break;
        }
        j++;
    }
    if (j >= src.length) throw new Error("незакрытый тег");
    const text = src.slice(i, j + 1);
    const m = /^<\s*\/?\s*([a-zA-Z][a-zA-Z0-9-]*)/.exec(text);
    return { text, start: i, end: j + 1, name: m ? m[1].toLowerCase() : "", closing: /^<\s*\//.test(text) };
};

const minifyHtml = (src) => {
    const lowerSrc = src.toLowerCase();
    const parts = [];
    const n = src.length;
    let i = 0;
    while (i < n) {
        if (src.startsWith("<!--", i)) {
            const end = src.indexOf("-->", i + 4);
            if (end === -1) throw new Error("незакрытый комментарий");
            parts.push({ type: "comment" });
            i = end + 3;
            continue;
        }
        if (src[i] === "<") {
            if (src[i + 1] === "!" || src[i + 1] === "?") {
                const end = src.indexOf(">", i);
                if (end === -1) throw new Error("незакрытое объявление");
                parts.push({ type: "tag", text: src.slice(i, end + 1), name: "!doctype" });
                i = end + 1;
                continue;
            }
            const tag = scanHtmlTag(src, i);
            if (!tag.closing && HTML_PRESERVE.has(tag.name) && !/\/\s*>$/.test(tag.text)) {
                let from = tag.end;
                let closeTag = null;
                while (true) {
                    const idx = lowerSrc.indexOf("</" + tag.name, from);
                    if (idx === -1) throw new Error("не найден закрывающий тег " + tag.name);
                    const after = lowerSrc[idx + 2 + tag.name.length];
                    if (after === ">" || after === undefined || isWs(after)) {
                        closeTag = scanHtmlTag(src, idx);
                        break;
                    }
                    from = idx + 1;
                }
                parts.push({ type: "tag", text: tag.text, name: tag.name });
                const content = src.slice(tag.end, closeTag.start);
                if (content) parts.push({ type: "raw", text: content, name: tag.name });
                parts.push({ type: "tag", text: closeTag.text, name: closeTag.name });
                i = closeTag.end;
                continue;
            }
            parts.push({ type: "tag", text: tag.text, name: tag.name });
            i = tag.end;
            continue;
        }
        let j = src.indexOf("<", i);
        if (j === -1) j = n;
        parts.push({ type: "text", text: src.slice(i, j) });
        i = j;
    }
    let out = "";
    let prev = null;
    const blockish = (part) => part.type === "text" ? false : HTML_BLOCK.has(part.name);
    for (let k = 0; k < parts.length; k++) {
        const part = parts[k];
        if (part.type === "comment") continue;
        if (part.type === "text") {
            if (/^\s*$/.test(part.text)) {
                const next = parts[k + 1];
                if (prev && next && next.type !== "comment" && !blockish(prev) && !blockish(next)) out += " ";
                continue;
            }
            let text = part.text.replace(/\s+/g, " ");
            if (!prev) text = text.replace(/^ /, "");
            if (k === parts.length - 1) text = text.replace(/ $/, "");
            out += text;
            prev = { type: "text" };
            continue;
        }
        out += part.text;
        prev = part;
    }
    return out.trim();
};

const validateJs = (file, rel) => {
    let run = spawnSync(process.execPath, ["--check", file], { encoding: "utf8" });
    if (run.status === 0) return;
    const mjs = path.join(os.tmpdir(), "sworld-js-check-" + process.pid + ".mjs");
    fs.writeFileSync(mjs, fs.readFileSync(file));
    run = spawnSync(process.execPath, ["--check", mjs], { encoding: "utf8" });
    fs.rmSync(mjs, { force: true });
    if (run.status === 0) return;
    const details = (run.stderr || "").trim().split("\n").slice(0, 3).join(" | ");
    fail(rel + ": " + (details || "node --check не прошёл"));
};

const walk = (dir, base, acc) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (entry.name.startsWith(".")) continue;
        const full = path.join(dir, entry.name);
        const rel = path.relative(base, full);
        if (entry.isDirectory()) walk(full, base, acc);
        else acc.push(rel);
    }
    return acc;
};

const files = walk(SRC_DIR, SRC_DIR, []).filter((rel) => rel !== "release" && !rel.startsWith("release" + path.sep) && rel !== "release.tmp" && !rel.startsWith("release.tmp" + path.sep)).sort();

fs.rmSync(TMP_OUT, { recursive: true, force: true });

const stats = { js: { count: 0, before: 0, after: 0 }, css: { count: 0, before: 0, after: 0 }, html: { count: 0, before: 0, after: 0 }, copy: { count: 0, bytes: 0 } };
const minifiers = { ".js": minifyJs, ".css": minifyCss, ".html": minifyHtml };
let current = "";

try {
    for (const rel of files) {
        current = rel;
        const srcPath = path.join(SRC_DIR, rel);
        const outPath = path.join(TMP_OUT, rel);
        const ext = path.extname(rel).toLowerCase();
        const minify = minifiers[ext];
        if (!minify) {
            fs.mkdirSync(path.dirname(outPath), { recursive: true });
            fs.copyFileSync(srcPath, outPath);
            stats.copy.count++;
            stats.copy.bytes += fs.statSync(srcPath).size;
            continue;
        }
        const original = fs.readFileSync(srcPath).toString("utf8");
        const built = minify(original);
        fs.mkdirSync(path.dirname(outPath), { recursive: true });
        fs.writeFileSync(outPath, Buffer.from(built, "utf8"));
        if (ext === ".js") validateJs(outPath, rel);
        const bucket = stats[ext.slice(1)];
        bucket.count++;
        bucket.before += Buffer.byteLength(original, "utf8");
        bucket.after += Buffer.byteLength(built, "utf8");
    }
} catch (e) {
    fail(current + ": " + (e && e.message ? e.message : e));
}

let swapped = false;
for (let attempt = 0; attempt < 10 && !swapped; attempt++) {
    try {
        fs.rmSync(OUT_DIR, { recursive: true, force: true });
        fs.renameSync(TMP_OUT, OUT_DIR);
        swapped = true;
    } catch (e) {
        if (attempt === 9) fail("не удалось заменить release: " + (e && e.message ? e.message : e));
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 300);
    }
}

const pct = (before, after) => before === 0 ? "0%" : "-" + Math.round((1 - after / before) * 100) + "%";
let totalBefore = 0;
let totalAfter = 0;
for (const key of ["js", "css", "html"]) {
    const s = stats[key];
    if (s.count === 0) continue;
    log(key + ": " + s.count + " файлов, " + s.before + " → " + s.after + " байт (" + pct(s.before, s.after) + ")");
    totalBefore += s.before;
    totalAfter += s.after;
}
if (stats.copy.count > 0) log("копий без изменений: " + stats.copy.count + " файлов, " + stats.copy.bytes + " байт");
totalBefore += stats.copy.bytes;
totalAfter += stats.copy.bytes;
log("итог: " + totalBefore + " → " + totalAfter + " байт (" + pct(totalBefore, totalAfter) + ")");
log("release готов: " + OUT_DIR);
BUILD_EOF

echo "build: сборка клиента: $SRC_DIR → $OUT_DIR"
node "$TMP_JS" "$SRC_DIR" "$OUT_DIR"