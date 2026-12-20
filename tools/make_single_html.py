#!/usr/bin/env python3
"""Pack the Godot web export (build/web) into ONE self-contained HTML file.

    python tools/make_single_html.py            -> build/crewbreak.html

The engine (.wasm) and game data (.pck) are gzip-compressed, base64-encoded
and embedded in the page. A small loader intercepts the engine's fetch()
calls and the audio worklet, so the file works from any static host, an
upload to itch.io, or simply double-clicked from disk (file://).
Requires a browser with DecompressionStream (Chrome/Edge 80+, Firefox 113+,
Safari 16.4+).
"""
import base64
import gzip
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEB = os.path.join(ROOT, "build", "web")
OUT = os.path.join(ROOT, "build", "crewbreak.html")


def read(name, mode="rb"):
    with open(os.path.join(WEB, name), mode) as f:
        return f.read()


def b64gz(name):
    return base64.b64encode(gzip.compress(read(name), 9)).decode("ascii")


def main():
    if not os.path.isfile(os.path.join(WEB, "index.html")):
        sys.exit("Export the Web preset to build/web first (see README).")
    html = read("index.html", "r")
    engine_js = read("index.js", "r")
    worklet_js = read("index.audio.worklet.js", "r")
    icon = base64.b64encode(read("index.icon.png")).decode("ascii")
    touch_icon = base64.b64encode(read("index.apple-touch-icon.png")).decode("ascii")

    loader = """<script>
(function () {
  // Embedded files: gzip + base64 payloads stored in <script type="text/plain"> tags.
  const EMBEDDED = { "index.wasm": "cb-wasm", "index.pck": "cb-pck" };
  const TYPES = { "index.wasm": "application/wasm", "index.pck": "application/octet-stream" };
  const cache = {};
  const nativeFetch = window.fetch.bind(window);
  function unpack(name) {
    if (!cache[name]) {
      cache[name] = (async () => {
        const b64 = document.getElementById(EMBEDDED[name]).textContent.trim();
        const raw = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
        const stream = new Blob([raw]).stream().pipeThrough(new DecompressionStream("gzip"));
        return await new Response(stream).arrayBuffer();
      })();
    }
    return cache[name];
  }
  window.fetch = function (input, init) {
    const url = typeof input === "string" ? input : (input && input.url) || "";
    const name = url.split("?")[0].split("/").pop();
    if (EMBEDDED[name]) {
      return unpack(name).then((buf) => new Response(buf, {
        status: 200,
        headers: { "Content-Type": TYPES[name], "Content-Length": String(buf.byteLength) },
      }));
    }
    return nativeFetch(input, init);
  };
  // The audio worklet is loaded by URL: serve it from an in-memory blob.
  const workletSrc = document.getElementById("cb-worklet").textContent;
  // data: URL rather than blob: so it also loads on file:// (opaque origin).
  const workletUrl = "data:text/javascript;base64," + btoa(unescape(encodeURIComponent(workletSrc)));
  if (window.AudioWorklet && AudioWorklet.prototype.addModule) {
    const nativeAdd = AudioWorklet.prototype.addModule;
    AudioWorklet.prototype.addModule = function (url, opts) {
      if (String(url).indexOf("audio.worklet.js") >= 0) url = workletUrl;
      return nativeAdd.call(this, url, opts);
    };
  }
  // Opened straight from disk: service workers are unavailable there.
  if (location.protocol === "file:" && navigator.serviceWorker) {
    try {
      Object.defineProperty(navigator, "serviceWorker", { configurable: true, value: {
        getRegistration: () => Promise.resolve(undefined),
        register: () => Promise.resolve(undefined),
        addEventListener: () => {},
      } });
    } catch (e) { /* ignore */ }
  }
  if (!window.DecompressionStream) {
    document.addEventListener("DOMContentLoaded", () => {
      const n = document.getElementById("status-notice");
      if (n) { n.style.display = "block"; n.textContent = "This browser is too old to run Crewbreak (DecompressionStream missing)."; }
    });
  }
})();
</script>"""

    payload = (
        '<script type="text/plain" id="cb-wasm">' + b64gz("index.wasm") + "</script>\n"
        '<script type="text/plain" id="cb-pck">' + b64gz("index.pck") + "</script>\n"
        '<script type="text/plain" id="cb-worklet">' + worklet_js.replace("</script", "<\\/script") + "</script>\n"
    )

    html = html.replace('href="index.icon.png"', 'href="data:image/png;base64,' + icon + '"')
    html = html.replace('href="index.apple-touch-icon.png"', 'href="data:image/png;base64,' + touch_icon + '"')
    tag = '<script src="index.js"></script>'
    if tag not in html:
        sys.exit("Unexpected export layout: engine script tag not found.")
    html = html.replace(tag, payload + loader + "\n<script>\n" + engine_js.replace("</script", "<\\/script") + "\n</script>")
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(html)
    print("Wrote %s (%.1f MB)" % (OUT, os.path.getsize(OUT) / 1e6))


if __name__ == "__main__":
    main()
