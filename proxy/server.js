// Crewbreak optional LLM proxy (Node.js 18+, no dependencies).
//
// Keeps the Anthropic API key on the server instead of in each player's
// browser. The key is read ONLY from the ANTHROPIC_API_KEY environment
// variable and is never sent to the client.
//
//   ANTHROPIC_API_KEY=... node proxy/server.js
//   PORT=8787 ALLOWED_ORIGIN=https://you.itch.io node proxy/server.js
//
// Then enter http://localhost:8787/v1/messages (or your deployed URL) as the
// "Proxy URL" in the game's SETTINGS.

const http = require("http");
const https = require("https");

const PORT = parseInt(process.env.PORT || "8787", 10);
const API_KEY = process.env.ANTHROPIC_API_KEY || "";
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN || "*";
const ALLOWED_MODELS = ["claude-haiku-5-5"];
const MAX_TOKENS_CAP = 1200;
const MAX_BODY_BYTES = 200 * 1024;
const RATE_LIMIT_PER_MINUTE = parseInt(process.env.RATE_LIMIT || "30", 10);

if (!API_KEY) {
  console.error("Set the ANTHROPIC_API_KEY environment variable first.");
  process.exit(1);
}

const hits = new Map(); // ip -> [timestamps]

function rateLimited(ip) {
  const now = Date.now();
  const list = (hits.get(ip) || []).filter((t) => now - t < 60000);
  list.push(now);
  hits.set(ip, list);
  return list.length > RATE_LIMIT_PER_MINUTE;
}

function cors(res) {
  res.setHeader("Access-Control-Allow-Origin", ALLOWED_ORIGIN);
  res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "content-type, anthropic-version");
  res.setHeader("Access-Control-Max-Age", "86400");
}

function reply(res, status, obj) {
  res.writeHead(status, { "content-type": "application/json" });
  res.end(JSON.stringify(obj));
}

const server = http.createServer((req, res) => {
  cors(res);
  if (req.method === "OPTIONS") {
    res.writeHead(204);
    return res.end();
  }
  if (req.method !== "POST" || !req.url.startsWith("/v1/messages")) {
    return reply(res, 404, { error: { type: "not_found", message: "POST /v1/messages only" } });
  }
  const ip = req.socket.remoteAddress || "?";
  if (rateLimited(ip)) {
    return reply(res, 429, { error: { type: "rate_limit", message: "Too many requests" } });
  }
  let size = 0;
  const chunks = [];
  req.on("data", (c) => {
    size += c.length;
    if (size > MAX_BODY_BYTES) {
      reply(res, 413, { error: { type: "too_large", message: "Body too large" } });
      req.destroy();
      return;
    }
    chunks.push(c);
  });
  req.on("end", () => {
    if (res.writableEnded) return;
    let body;
    try {
      body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    } catch (e) {
      return reply(res, 400, { error: { type: "bad_json", message: "Invalid JSON" } });
    }
    if (!ALLOWED_MODELS.includes(body.model)) body.model = ALLOWED_MODELS[0];
    body.max_tokens = Math.min(parseInt(body.max_tokens || 600, 10), MAX_TOKENS_CAP);
    delete body.stream;
    const data = JSON.stringify(body);
    const upstream = https.request(
      {
        hostname: "api.anthropic.com",
        path: "/v1/messages",
        method: "POST",
        headers: {
          "content-type": "application/json",
          "content-length": Buffer.byteLength(data),
          "anthropic-version": req.headers["anthropic-version"] || "2026-10-21",
          "x-api-key": API_KEY,
        },
        timeout: 20000,
      },
      (up) => {
        res.writeHead(up.statusCode || 502, { "content-type": "application/json" });
        up.pipe(res);
      }
    );
    upstream.on("timeout", () => upstream.destroy(new Error("timeout")));
    upstream.on("error", (e) => {
      if (!res.headersSent) reply(res, 502, { error: { type: "upstream", message: e.message } });
    });
    upstream.end(data);
  });
});

server.listen(PORT, () => {
  console.log(`Crewbreak proxy listening on http://localhost:${PORT}/v1/messages`);
});
