// tests/lib/http.js
const DEFAULT_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) sWorldIntegrationTests/1.0";

export function createHttpClient(baseUrl) {
    let cookie = null;

    const request = async (method, path, options = {}) => {
        const { body, headers = {}, timeoutMs = 15000 } = options;
        const requestHeaders = { "user-agent": DEFAULT_UA, connection: "close", ...headers };
        if (cookie && requestHeaders.cookie === undefined) requestHeaders.cookie = cookie;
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
            const name = pair.slice(0, eq).trim();
            const value = pair.slice(eq + 1).trim();
            if (name === "auth_token") cookie = value === "" ? null : pair;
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
            return cookie;
        },
        bearer: (token) => ({ authorization: `Bearer ${token}` })
    };
}