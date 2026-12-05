// tests/lib/http.js
export const TEST_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36";

export function createHttpClient(baseUrl) {
    const jar = new Map();

    const cookieHeader = () => {
        if (jar.size === 0) return null;
        return [...jar.values()].join("; ");
    };

    const request = async (method, path, options = {}) => {
        const { body, headers = {}, timeoutMs = 15000 } = options;
        const requestHeaders = { "user-agent": TEST_UA, connection: "close", ...headers };
        if (jar.size > 0 && requestHeaders.cookie === undefined) requestHeaders.cookie = cookieHeader();
        let payload;
        if (body !== undefined) {
            payload = JSON.stringify(body);
            requestHeaders["content-type"] = "application/json";
        }
        const response = await fetch(baseUrl + path, {
            method,
            headers: requestHeaders,
            body: payload,
            signal: AbortSignal.timeout(timeoutMs)
        });
        for (const raw of response.headers.getSetCookie()) {
            const pair = raw.split(";")[0].trim();
            const eq = pair.indexOf("=");
            if (eq < 0) continue;
            const name = pair.slice(0, eq).trim();
            const value = pair.slice(eq + 1).trim();
            if (value === "" || /max-age=0/i.test(raw)) jar.delete(name);
            else jar.set(name, `${name}=${value}`);
        }
        const text = await response.text();
        let data = null;
        try {
            data = JSON.parse(text);
        } catch {
            data = text;
        }
        return { status: response.status, body: data, text, headers: response.headers };
    };

    return {
        get: (path, options) => request("GET", path, options),
        post: (path, body, options) => request("POST", path, { body, ...options }),
        get cookie() {
            return jar.get("auth_token") || null;
        },
        get cookieHeader() {
            return cookieHeader();
        },
        bearer: (token) => ({ authorization: `Bearer ${token}` })
    };
}