import json, sys, time, base64, urllib.request, os
import websocket

url = sys.argv[1]
label = sys.argv[2] if len(sys.argv) > 2 else 'run'
timeout_s = float(sys.argv[3]) if len(sys.argv) > 3 else 600.0
inject = sys.argv[4] if len(sys.argv) > 4 else ''
base = os.environ.get('CDP_BASE', 'http://127.0.0.1:9222')

def http(path, method='GET'):
    req = urllib.request.Request(base + path, method=method)
    with urllib.request.urlopen(req, timeout=10) as r:
        return r.read().decode('utf-8', 'replace')
try:
    for t in json.loads(http('/json/list')):
        if t.get('type') == 'page':
            try: http('/json/close/' + t['id'], method='PUT')
            except Exception: pass
except Exception: pass
time.sleep(0.5)
try: page = json.loads(http('/json/new?about:blank', method='PUT'))
except Exception: page = [t for t in json.loads(http('/json/list')) if t.get('type') == 'page'][0]

ws = websocket.create_connection(page['webSocketDebuggerUrl'], timeout=15, suppress_origin=True)
idc = [0]
wall_start = time.time()
logs = []
nav_wall = [None]

def handle(msg):
    m = msg.get('method')
    if m == 'Runtime.consoleAPICalled':
        args = [a.get('value', a.get('description', '')) for a in msg['params'].get('args', [])]
        ts = msg['params'].get('timestamp')
        rel = (ts / 1000.0 - wall_start) if ts else (time.time() - wall_start)
        if nav_wall[0] and ts and ts / 1000.0 < nav_wall[0] - 1.0:
            return
        line = ' '.join(str(a) for a in args)
        logs.append((rel, line))
        if any(k in line for k in ('TPS-WARMUP', '[GRIT-WARMUP]', '[MEASURE]', 'Godot Engine', 'WebGPU 1.0', 'Build configuration')):
            print('C %.3f %s' % (rel, line), flush=True)
    elif m == 'Log.entryAdded':
        e = msg['params']['entry']
        print('L %.3f [%s] %s' % (time.time() - wall_start, e.get('level'), e.get('text')), flush=True)

def send(method, params=None):
    idc[0] += 1
    ws.send(json.dumps({'id': idc[0], 'method': method, 'params': params or {}}))
    return idc[0]

def pump_until(mid, deadline):
    while True:
        rem = deadline - time.time()
        if rem <= 0: raise TimeoutError('cdp')
        ws.settimeout(min(2.0, rem))
        try: msg = json.loads(ws.recv())
        except websocket.WebSocketTimeoutException: continue
        if 'id' in msg and msg['id'] == mid: return msg
        if 'method' in msg: handle(msg)

def pump_until_console(marker, deadline):
    while time.time() < deadline:
        if any(marker in l for _, l in logs): return True
        ws.settimeout(min(2.0, max(0.1, deadline - time.time())))
        try: msg = json.loads(ws.recv())
        except websocket.WebSocketTimeoutException: continue
        except Exception: return False
        if 'method' in msg: handle(msg)
    return any(marker in l for _, l in logs)

INSTR = r"""
(function(){
  window.__mT0 = performance.now();
  console.log('[MEASURE] script_injected');
  var report = function(tag){ console.log('[MEASURE] ' + tag + ' page_ms=' + Math.round(performance.now())); };
  document.addEventListener('DOMContentLoaded', function(){
    report('dom_ready');
    try {
      var obs = new MutationObserver(function(){
        if (!document.getElementById('status')) { report('status_removed'); obs.disconnect(); }
      });
      obs.observe(document.body, {childList:true, subtree:true});
      if (!document.getElementById('status')) report('status_removed');
    } catch (e) { console.log('[MEASURE] obs_error ' + e); }
  });
})();
"""

deadline = time.time() + timeout_s
for m in ('Runtime.enable', 'Page.enable', 'Log.enable'):
    pump_until(send(m), deadline)
pump_until(send('Page.addScriptToEvaluateOnNewDocument', {'source': INSTR}), deadline)
if inject:
    pump_until(send('Page.addScriptToEvaluateOnNewDocument', {'source': open(inject).read()}), deadline)
nav_wall[0] = time.time()
pump_until(send('Page.navigate', {'url': url}), deadline)
print('NAVIGATED', flush=True)
ok = pump_until_console('[MEASURE] status_removed', min(deadline, time.time() + 300))
print('STATUS_REMOVED_SEEN=%s' % ok, flush=True)
time.sleep(6.0)
click_wall = time.time()
print('SEND_ENTER at %.3f' % (click_wall - wall_start), flush=True)
try:
    pump_until(send('Input.dispatchKeyEvent', {'type': 'keyDown', 'key': 'Enter', 'code': 'Enter', 'windowsVirtualKeyCode': 13, 'nativeVirtualKeyCode': 13}), min(deadline, time.time() + 60))
    pump_until(send('Input.dispatchKeyEvent', {'type': 'keyUp', 'key': 'Enter', 'code': 'Enter', 'windowsVirtualKeyCode': 13, 'nativeVirtualKeyCode': 13}), min(deadline, time.time() + 60))
except TimeoutError:
    print('ENTER dispatch timed out', flush=True)
done = pump_until_console('TPS-WARMUP] done', min(deadline, time.time() + 420))
print('WARMUP_DONE_SEEN=%s' % done, flush=True)

def first(marker):
    for t, l in logs:
        if marker in l: return t
    return None
sr = first('[MEASURE] status_removed')
wb = first('[TPS-WARMUP] begin')
la = first('level added in')
wd = first('[TPS-WARMUP] done')
warm_done = first('[GRIT-WARMUP] DONE')
print('SUMMARY nav_to_status=%.2f status_to_enter=%.2f enter_to_begin=%.2f begin_to_level_added=%.2f warmup_phase=%.2f enter_to_done=%.2f warmup_marker_to_done=%.2f' % (
    sr - nav_wall[0] if sr else -1,
    click_wall - (sr + wall_start) if sr else -1,
    (wb - click_wall) if wb else -1,
    (la - wb) if (la and wb) else -1,
    (wd - wb) if (wd and wb) else -1,
    (wd - click_wall) if wd else -1,
    (warm_done - nav_wall[0]) if warm_done else -1))
print('REPLAY_DONE_AT=%.2f' % (warm_done - nav_wall[0]) if warm_done else 'REPLAY_DONE_AT=-1')
with open('/tmp/%s.log' % label, 'w') as f:
    for t, l in logs:
        f.write('%.3f %s\n' % (t, l))
print('SAVED /tmp/%s.log' % label, flush=True)
try:
    res = pump_until(send('Page.captureScreenshot', {'format': 'png'}), min(deadline, time.time() + 30))
    data = res.get('result', {}).get('data')
    if data:
        open('/tmp/%s.png' % label, 'wb').write(base64.b64decode(data))
        print('SHOT /tmp/%s.png' % label, flush=True)
except Exception as e:
    print('shot err', e, flush=True)
try: http('/json/close/' + page['id'], method='PUT')
except Exception: pass
ws.close()
