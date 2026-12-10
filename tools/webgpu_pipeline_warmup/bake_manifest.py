import json, sys, time, urllib.request, os
import websocket
url, inject_path = sys.argv[1], sys.argv[2]
timeout_s = float(sys.argv[3]) if len(sys.argv) > 3 else 650.0
post_url = sys.argv[4] if len(sys.argv) > 4 else ''
base = os.environ.get('CDP_BASE','http://127.0.0.1:9222')
def http(p, method='GET'):
    req = urllib.request.Request(base+p, method=method)
    with urllib.request.urlopen(req, timeout=10) as r: return r.read().decode('utf-8','replace')
try:
    for t in json.loads(http('/json/list')):
        if t.get('type')=='page':
            try: http('/json/close/'+t['id'], method='PUT')
            except Exception: pass
except Exception: pass
time.sleep(0.5)
page = json.loads(http('/json/new?about:blank', method='PUT'))
ws = websocket.create_connection(page['webSocketDebuggerUrl'], timeout=15, suppress_origin=True)
idc=[0]; wall=time.time(); logs=[]
def handle(m):
    t=m.get('method')
    if t=='Runtime.consoleAPICalled':
        args=[str(a.get('value', a.get('description',''))) for a in m['params'].get('args',[])]
        line=' '.join(args); logs.append((time.time()-wall,line))
        if any(k in line for k in ('TPS-WARMUP','GRIT-REC','Godot Engine','ERROR')): print('C %.1f %s' % (time.time()-wall, line[:300]), flush=True)
    elif t=='Runtime.exceptionThrown':
        print('EXC %.1f %s' % (time.time()-wall, str(m['params'].get('exceptionDetails',{}))[:300]), flush=True)
def send(method, params=None):
    idc[0]+=1; ws.send(json.dumps({'id':idc[0],'method':method,'params':params or {}})); return idc[0]
def pump(mid, deadline):
    while True:
        rem=deadline-time.time()
        if rem<=0: raise TimeoutError()
        ws.settimeout(min(2.0,rem))
        try: msg=json.loads(ws.recv())
        except websocket.WebSocketTimeoutException: continue
        if 'id' in msg and msg['id']==mid: return msg
        if 'method' in msg: handle(msg)
def pump_until_console(marker, deadline):
    while time.time()<deadline:
        if any(marker in l for _,l in logs): return True
        ws.settimeout(min(2.0,max(0.1,deadline-time.time())))
        try: msg=json.loads(ws.recv())
        except websocket.WebSocketTimeoutException: continue
        except Exception: return False
        if 'method' in msg: handle(msg)
    return any(marker in l for _,l in logs)
def evaluate(expr, deadline, await_promise=False):
    r=pump(send('Runtime.evaluate',{'expression':expr,'returnByValue':True,'awaitPromise':await_promise}),deadline)
    return r.get('result',{}).get('result',{}).get('value')
deadline=time.time()+timeout_s
for m in ('Runtime.enable','Page.enable','Log.enable'): pump(send(m),deadline)
pump(send('Page.addScriptToEvaluateOnNewDocument',{'source':open(inject_path).read()}),deadline)
pump(send('Page.navigate',{'url':url}),deadline)
print('NAVIGATED',flush=True)
# fixed menu wait, then play
t=time.time()
while time.time()<t+60:
    ws.settimeout(min(1.0,max(0.1,t+60-time.time())))
    try: msg=json.loads(ws.recv())
    except websocket.WebSocketTimeoutException: continue
    if 'method' in msg: handle(msg)
print('MENU_WAIT_DONE %.1f' % (time.time()-wall), flush=True)
pump(send('Input.dispatchKeyEvent',{'type':'keyDown','key':'Enter','code':'Enter','windowsVirtualKeyCode':13}), deadline)
pump(send('Input.dispatchKeyEvent',{'type':'keyUp','key':'Enter','code':'Enter','windowsVirtualKeyCode':13}), deadline)
print('PRESSED_PLAY %.1f' % (time.time()-wall), flush=True)
done=pump_until_console('TPS-WARMUP] done', min(deadline,time.time()+420))
print('WARMUP_DONE',done,flush=True)
time.sleep(5)
try:
    stats=evaluate("JSON.stringify({shaders:__grit_manifest.shaders.length,bgls:__grit_manifest.bgls.length,layouts:__grit_manifest.layouts.length,render:__grit_manifest.render.length,compute:__grit_manifest.compute.length})", min(deadline,time.time()+60))
    print('MANIFEST_STATS',stats,flush=True)
    if post_url:
        res=evaluate("window.__grit_dump(%s)" % json.dumps(post_url), min(deadline,time.time()+180), await_promise=True)
        print('DUMP',res,flush=True)
except Exception as e: print('DUMP_ERR',e,flush=True)
for t,l in logs:
    if 'TPS-WARMUP] done' in l: print('DONE_LINE %.1f %s' % (t,l))
try: http('/json/close/'+page['id'], method='PUT')
except Exception: pass
ws.close()
