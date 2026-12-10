(function(){
  if (window.__grit_recorder_installed) return;
  window.__grit_recorder_installed = true;
  const M = { shaders: [], bgls: [], layouts: [], render: [], compute: [] };
  const codeIndex = new Map();
  const shaderIdx = new WeakMap();
  const bglIdx = new WeakMap();
  const layoutIdx = new WeakMap();
  const seen = new Set();
  const origLog = console.log;

  function tag(){
    const ua = navigator.userAgent || '';
    let os = 'mac';
    if (ua.indexOf('Windows') >= 0) os = 'win';
    else if (ua.indexOf('Mac') >= 0) os = 'mac';
    else if (ua.indexOf('Linux') >= 0 || ua.indexOf('CrOS') >= 0) os = 'linux';
    let br = 'chromium';
    if (ua.indexOf('Firefox') >= 0) br = 'firefox';
    else if (ua.indexOf('Safari') >= 0 && ua.indexOf('Chrome') < 0 && ua.indexOf('Chromium') < 0) br = 'safari';
    return br + '-' + os;
  }
  M.meta = { tag: tag(), ua: navigator.userAgent || '', date: new Date().toISOString() };
  M.trimmed = false;
  window.__grit_manifest = M;

  console.log = function() {
    try {
      if (!M.meta.engine && arguments.length > 0 && String(arguments[0]).indexOf('Godot Engine v') >= 0) {
        M.meta.engine = String(arguments[0]);
      }
    } catch (e) {}
    return origLog.apply(console, arguments);
  };

  function plain(v) {
    if (v === null || typeof v !== 'object') return v;
    if (shaderIdx.has(v)) return { __s: shaderIdx.get(v) };
    if (layoutIdx.has(v)) return { __l: layoutIdx.get(v) };
    if (bglIdx.has(v)) return { __b: bglIdx.get(v) };
    if (Array.isArray(v)) return v.map(plain);
    const o = {};
    for (const k of Object.keys(v)) o[k] = plain(v[k]);
    return o;
  }
  function recordPipeline(kind, desc) {
    try {
      const rec = plain(desc);
      const key = kind + '|' + JSON.stringify(rec);
      if (seen.has(key)) return;
      seen.add(key);
      (kind === 'render' ? M.render : M.compute).push(rec);
    } catch (e) { console.log('[GRIT-REC] record error ' + e); }
  }
  function install() {
    if (typeof GPUDevice === 'undefined' || !GPUDevice.prototype) { setTimeout(install, 10); return; }
    const P = GPUDevice.prototype;
    const origSM = P.createShaderModule;
    P.createShaderModule = function(desc) {
      const code = desc && desc.code !== undefined ? String(desc.code) : '';
      let idx = codeIndex.get(code);
      if (idx === undefined) { idx = M.shaders.length; M.shaders.push({ code }); codeIndex.set(code, idx); }
      const mod = origSM.call(this, desc);
      shaderIdx.set(mod, idx);
      return mod;
    };
    const origBGL = P.createBindGroupLayout;
    P.createBindGroupLayout = function(desc) {
      const d = plain(desc);
      const idx = M.bgls.length; M.bgls.push(d);
      const bgl = origBGL.call(this, desc);
      bglIdx.set(bgl, idx);
      return bgl;
    };
    const origPL = P.createPipelineLayout;
    P.createPipelineLayout = function(desc) {
      const refs = desc.bindGroupLayouts.map(function(x){ return x === null || x === undefined ? null : (bglIdx.has(x) ? bglIdx.get(x) : null); });
      const idx = M.layouts.length; M.layouts.push({ bindGroupLayouts: refs });
      const pl = origPL.call(this, desc);
      layoutIdx.set(pl, idx);
      return pl;
    };
    const wrapSync = function(name, kind) { const orig = P[name]; if (!orig) return; P[name] = function(desc) { recordPipeline(kind, desc); return orig.call(this, desc); }; };
    const wrapAsync = function(name, kind) { const orig = P[name]; if (!orig) return; P[name] = function(desc) { recordPipeline(kind, desc); return orig.call(this, desc); }; };
    wrapSync('createRenderPipeline', 'render');
    wrapAsync('createRenderPipelineAsync', 'render');
    wrapSync('createComputePipeline', 'compute');
    wrapAsync('createComputePipelineAsync', 'compute');
    console.log('[GRIT-REC] installed');
  }
  install();
  window.__grit_dump = async function(url) {
    if (!M.meta.engine) M.meta.engine = 'unknown';
    const json = JSON.stringify(M);
    if (url) {
      const r = await fetch(url, { method: 'POST', body: json });
      return 'posted ' + json.length + ' bytes status ' + r.status;
    }
    return 'size ' + json.length;
  };
})();
