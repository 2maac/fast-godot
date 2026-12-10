#!/usr/bin/env python3
"""Bake a WebGPU pipeline manifest for a Godot web export (CI friendly).

Records every WebGPU shader module / bind group layout / render+compute pipeline
descriptor the engine creates during a scripted play-through, then writes a
gzipped manifest next to the export (`res://warmup/grit_manifest_<tag>.json.gz`).

  python3 bake.py --browser chromium --serve-dir build/web \
      --out res://warmup/grit_manifest_chromium-mac.json.gz
  python3 bake.py --browser firefox --serve-dir build/web --no-launch \
      --url http://127.0.0.1:8125/index.html --out ...

Chromium: connects to (or launches) a browser with --remote-debugging-port.
Firefox:  connects to (or launches) a browser with --remote-debugging-port
          (WebDriver BiDi; WebGPU on macOS needs dom.webgpu.enabled=true).
"""
import argparse, gzip, http.server, json, os, shutil, socketserver, subprocess, sys, tempfile, threading, time, urllib.request

ROOT = os.path.dirname(os.path.abspath(__file__))
RECORD_JS = open(os.path.join(ROOT, "record.js")).read()
INSTRUMENT_JS = r"""() => {
  console.log('[BAKE] instrument injected');
  document.addEventListener('DOMContentLoaded', function(){
    if (!document.getElementById('canvas')) return;
    try {
      var obs = new MutationObserver(function(){
        if (!document.getElementById('status')) { console.log('[BAKE] status_removed'); obs.disconnect(); }
      });
      obs.observe(document.body, {childList:true, subtree:true});
      if (!document.getElementById('status')) console.log('[BAKE] status_removed');
    } catch (e) { console.log('[BAKE] obs_error ' + e); }
  });
}"""
FIREFOX_PREFS = """user_pref("dom.webgpu.enabled", true);
user_pref("dom.webgpu.workers.enabled", true);
user_pref("gfx.webrender.all", true);
user_pref("layers.acceleration.force-enabled", true);
user_pref("webgl.force-enabled", true);
"""

def log(*a):
    print(*a, flush=True)

# --------------------------------------------------------------------------
# Local server: serves the export with COOP/COEP and receives the manifest.
# --------------------------------------------------------------------------
class _Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
                      ".wasm": "application/wasm", ".pck": "application/octet-stream"}
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "cross-origin")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()
    def log_message(self, *a):
        pass
    def do_POST(self):
        if self.path.startswith("/__manifest"):
            n = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(n)
            with open(self.server.manifest_path, "wb") as f:
                f.write(body)
            log("manifest received: %d bytes" % len(body))
            self.send_response(200); self.send_header("Content-Length", "2"); self.end_headers(); self.wfile.write(b"ok")
        else:
            self.send_response(404); self.end_headers()

def start_server(serve_dir, manifest_path, port):
    handler = lambda *a, **kw: _Handler(*a, directory=serve_dir, **kw)
    srv = socketserver.ThreadingTCPServer(("0.0.0.0", port), handler)
    srv.allow_reuse_address = True
    srv.manifest_path = manifest_path
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv

# --------------------------------------------------------------------------
# Chromium over CDP
# --------------------------------------------------------------------------
def _http(url, method="GET"):
    req = urllib.request.Request(url, method=method)
    with urllib.request.urlopen(req, timeout=15) as r:
        return r.read().decode("utf-8", "replace")

def bake_chromium(args, url, post_url):
    import websocket
    base = "http://127.0.0.1:%d" % args.browser_port
    for _ in range(60):
        try:
            _http(base + "/json/version"); break
        except Exception:
            time.sleep(0.5)
    for t in json.loads(_http(base + "/json/list")):
        if t.get("type") == "page":
            try: _http(base + "/json/close/" + t["id"], method="PUT")
            except Exception: pass
    time.sleep(0.5)
    page = json.loads(_http(base + "/json/new?about:blank", method="PUT"))
    ws = websocket.create_connection(page["webSocketDebuggerUrl"], timeout=30, suppress_origin=True)
    ids = [0]; logs = []
    def send(method, params=None):
        ids[0] += 1
        ws.send(json.dumps({"id": ids[0], "method": method, "params": params or {}}))
        return ids[0]
    def pump(mid, deadline):
        while True:
            if time.time() > deadline: raise TimeoutError()
            ws.settimeout(min(2.0, max(0.1, deadline - time.time())))
            try: msg = json.loads(ws.recv())
            except Exception: continue
            if "id" in msg and msg["id"] == mid: return msg
            if "method" in msg: handle(msg)
    def handle(msg):
        if msg.get("method") == "Runtime.consoleAPICalled":
            args2 = [str(a.get("value", a.get("description", ""))) for a in msg["params"].get("args", [])]
            logs.append(" ".join(args2))
    def wait_marker(marker, deadline):
        while time.time() < deadline:
            if any(marker in l for l in logs): return True
            ws.settimeout(min(1.0, max(0.1, deadline - time.time())))
            try: msg = json.loads(ws.recv())
            except Exception: continue
            if "method" in msg: handle(msg)
        return any(marker in l for l in logs)
    def evaluate(expr, deadline, await_promise=False):
        r = pump(send("Runtime.evaluate", {"expression": expr, "returnByValue": True, "awaitPromise": await_promise}), deadline)
        return r.get("result", {}).get("result", {}).get("value")
    deadline = time.time() + args.timeout
    for m in ("Runtime.enable", "Page.enable", "Log.enable"): pump(send(m), deadline)
    pump(send("Page.addScriptToEvaluateOnNewDocument", {"source": "(" + INSTRUMENT_JS + ")();"}), deadline)
    pump(send("Page.addScriptToEvaluateOnNewDocument", {"source": RECORD_JS}), deadline)
    pump(send("Page.navigate", {"url": url}), deadline)
    log("navigated", url)
    if not wait_marker("[BAKE] status_removed", min(deadline, time.time() + args.menu_timeout)):
        raise SystemExit("menu did not become ready")
    log("menu ready")
    time.sleep(args.menu_settle)
    pump(send("Input.dispatchKeyEvent", {"type": "keyDown", "key": "Enter", "code": "Enter", "windowsVirtualKeyCode": 13}), deadline)
    pump(send("Input.dispatchKeyEvent", {"type": "keyUp", "key": "Enter", "code": "Enter", "windowsVirtualKeyCode": 13}), deadline)
    if args.done_marker:
        if not wait_marker(args.done_marker, min(deadline, time.time() + args.play_timeout)):
            log("warning: done marker not seen, recording for the remaining settle time")
    time.sleep(args.settle)
    res = evaluate("window.__grit_dump(%s)" % json.dumps(post_url), min(deadline, time.time() + 300), await_promise=True)
    log("dump:", res)
    try: _http(base + "/json/close/" + page["id"], method="PUT")
    except Exception: pass
    ws.close()

# --------------------------------------------------------------------------
# Firefox over WebDriver BiDi
# --------------------------------------------------------------------------
def bake_firefox(args, url, post_url):
    import websocket
    base = "ws://127.0.0.1:%d/session" % args.browser_port
    for _ in range(120):
        try:
            ws = websocket.create_connection(base, timeout=30, suppress_origin=True); break
        except Exception:
            time.sleep(0.5)
    else:
        raise SystemExit("could not connect to Firefox BiDi")
    ids = [0]; logs = []; session = [None]
    def send(method, params=None):
        ids[0] += 1
        m = {"id": ids[0], "method": method, "params": params or {}}
        if session[0]: m["session"] = session[0]
        ws.send(json.dumps(m)); return ids[0]
    def recv_until(mid):
        while True:
            m = json.loads(ws.recv())
            if m.get("type") == "event":
                if m.get("method") == "log.entryAdded":
                    p = m.get("params", {})
                    logs.append(str(p.get("text") or p.get("args", [])))
                continue
            if m.get("id") == mid:
                if m.get("type") == "error": raise RuntimeError(m.get("error"))
                return m.get("result", {})
    def cmd(method, params=None): return recv_until(send(method, params))
    session[0] = cmd("session.new", {"capabilities": {"alwaysMatch": {}}})["sessionId"]
    cmd("session.subscribe", {"events": ["log.entryAdded"]})
    tree = cmd("browsingContext.getTree", {})
    def first_ctx(nodes):
        for n in nodes:
            return n["context"]
        return None
    ctx = first_ctx(tree.get("contexts", []))
    if ctx is None:
        ctx = cmd("browsingContext.create", {"type": "tab"})["context"]
    def preload(src):
        cmd("script.addPreloadScript", {"functionDeclaration": src, "contexts": [ctx]})
    preload(INSTRUMENT_JS)
    preload("() => {\n" + RECORD_JS + "\n}")
    cmd("browsingContext.navigate", {"context": ctx, "url": url, "wait": "none"})
    log("navigated", url)
    def wait_marker(marker, deadline):
        while time.time() < deadline:
            if any(marker in l for l in logs): return True
            ws.settimeout(min(1.0, max(0.1, deadline - time.time())))
            try:
                m = json.loads(ws.recv())
            except Exception:
                continue
            if m.get("type") == "event" and m.get("method") == "log.entryAdded":
                p = m.get("params", {}); logs.append(str(p.get("text") or p.get("args", [])))
        return any(marker in l for l in logs)
    def evaluate(expr):
        r = cmd("script.evaluate", {"expression": expr, "target": {"context": ctx}, "awaitPromise": True})
        return r.get("result", {}).get("value")
    if not wait_marker("[BAKE] status_removed", time.time() + args.menu_timeout):
        raise SystemExit("menu did not become ready")
    log("menu ready")
    time.sleep(args.menu_settle)
    cmd("input.performActions", {"context": ctx, "actions": [{"type": "key", "id": "kb", "actions": [
        {"type": "keyDown", "value": "\uE007"}, {"type": "keyUp", "value": "\uE007"}]}]})
    if args.done_marker:
        if not wait_marker(args.done_marker, time.time() + args.play_timeout):
            log("warning: done marker not seen, recording for the remaining settle time")
    time.sleep(args.settle)
    log("dump:", evaluate("window.__grit_dump(%s)" % json.dumps(post_url)))
    try: cmd("session.end", {}); ws.close()
    except Exception: pass

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--browser", choices=["chromium", "firefox"], required=True)
    ap.add_argument("--serve-dir", required=True, help="export directory to serve")
    ap.add_argument("--out", required=True, help="output manifest path (.json.gz)")
    ap.add_argument("--url", default="", help="page URL (defaults to local server)")
    ap.add_argument("--port", type=int, default=8125, help="local HTTP server port")
    ap.add_argument("--browser-port", type=int, default=0, help="remote debugging port (default 9222/9223)")
    ap.add_argument("--no-launch", action="store_true", help="connect to an already running browser")
    ap.add_argument("--chromium", default="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    ap.add_argument("--firefox", default="/Applications/Firefox.app/Contents/MacOS/firefox")
    ap.add_argument("--profile", default="")
    ap.add_argument("--menu-timeout", type=float, default=300)
    ap.add_argument("--play-timeout", type=float, default=600)
    ap.add_argument("--settle", type=float, default=15, help="seconds to record after the play marker")
    ap.add_argument("--menu-settle", type=float, default=3)
    ap.add_argument("--done-marker", default="", help="console marker for 'first level frame done'")
    ap.add_argument("--timeout", type=float, default=1200)
    args = ap.parse_args()
    args.browser_port = args.browser_port or (9222 if args.browser == "chromium" else 9223)

    port = args.port
    raw = args.out + ".raw"
    srv = start_server(args.serve_dir, raw, port)
    url = args.url or ("http://127.0.0.1:%d/index.html" % port)
    # Never let a bake record the warm-up replay itself: load the page with the
    # warm-up disabled so only the engine's own pipeline creations are captured.
    if "warmup=" not in url:
        url += ("&" if "?" in url else "?") + "warmup=0"
    from urllib.parse import urlparse
    _u = urlparse(url)
    post_url = "%s://%s/__manifest" % (_u.scheme, _u.netloc)
    proc = None
    tmpdir = None
    try:
        if not args.no_launch:
            if args.browser == "chromium":
                tmpdir = tempfile.mkdtemp(prefix="grit-bake-chrome-")
                proc = subprocess.Popen([args.chromium, "--headless=new", "--remote-debugging-port=%d" % args.browser_port,
                                         "--remote-allow-origins=*", "--user-data-dir=" + tmpdir, "--no-first-run",
                                         "--no-default-browser-check", "--ignore-certificate-errors", "about:blank"],
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            else:
                tmpdir = tempfile.mkdtemp(prefix="grit-bake-firefox-")
                open(os.path.join(tmpdir, "user.js"), "w").write(FIREFOX_PREFS)
                proc = subprocess.Popen([args.firefox, "--no-remote", "--profile", tmpdir,
                                         "--remote-debugging-port=%d" % args.browser_port, "about:blank"],
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(8)
        if args.browser == "chromium":
            bake_chromium(args, url, post_url)
        else:
            bake_firefox(args, url, post_url)
        data = open(raw, "rb").read()
        m = json.loads(data)
        tag = (m.get("meta") or {}).get("tag", "unknown")
        stats = {k: len(m.get(k, [])) for k in ("shaders", "bgls", "layouts", "render", "compute")}
        stats["tag"] = tag
        stats["engine"] = (m.get("meta") or {}).get("engine", "")
        gz = gzip.compress(data, 9)
        os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
        with open(args.out, "wb") as f:
            f.write(gz)
        log("baked %s -> %s (%d bytes raw, %d gz)" % (stats, args.out, len(data), len(gz)))
    finally:
        srv.shutdown()
        if proc is not None:
            proc.terminate()
            try: proc.wait(timeout=10)
            except Exception: proc.kill()
        if tmpdir: shutil.rmtree(tmpdir, ignore_errors=True)
        if os.path.exists(raw): os.remove(raw)

if __name__ == "__main__":
    main()
