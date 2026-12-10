/*
 * Grit pipeline warm-up for Godot web exports.
 *
 * Bakes:  python3 tools/webgpu_pipeline_warmup/bake_manifest.py ...  (per platform)
 * Ships:  grit_manifest_<win|mac>.json.gz next to index.html
 *
 * URL switches:
 *   ?warmup=0            disable warm-up (baseline)
 *   ?warmup=background   compile in the background while the engine boots
 *   (default)            block device creation until all pipelines are compiled
 *   ?warmup_manifest=X  override the manifest file
 */
(function(){
  if (window.__grit_replay_installed) return;
  window.__grit_replay_installed = true;

  function query(name){ try { return new URLSearchParams(location.search).get(name); } catch (e) { return null; } }
  const CFG = window.__GRIT_WARMUP_CONFIG || {};
  function platformTag(){
    const ua = navigator.userAgent || '';
    var os = 'mac';
    if (ua.indexOf('Windows') >= 0) os = 'win';
    else if (ua.indexOf('Mac') >= 0) os = 'mac';
    else if (ua.indexOf('Linux') >= 0 || ua.indexOf('CrOS') >= 0) os = 'linux';
    var br = 'chromium';
    if (ua.indexOf('Firefox') >= 0) br = 'firefox';
    else if (ua.indexOf('Safari') >= 0 && ua.indexOf('Chrome') < 0 && ua.indexOf('Chromium') < 0) br = 'safari';
    return br + '-' + os;
  }
  function mode(){
    const m = query('warmup');
    if (m === '0' || m === 'off' || m === 'false') return 'off';
    if (m === 'block' || m === 'force') return 'block';
    if (m === 'background') return 'background';
    if (CFG.mode === 'off' || CFG.mode === 'block' || CFG.mode === 'background') return CFG.mode;
    if (CFG.mode === 'Disabled' || CFG.mode === 0) return 'off';
    if (CFG.mode === 'Blocking' || CFG.mode === 2) return 'block';
    if (window.__GRIT_WARMUP_MODE) return window.__GRIT_WARMUP_MODE;
    return 'background';
  }
  function defaultManifest(){
    const override = window.__GRIT_WARMUP_MANIFEST || query('warmup_manifest');
    if (override) return override;
    const tag = platformTag();
    const base = CFG.manifest || '';
    if (base) {
      if (base.endsWith('/')) return base + 'grit_manifest_' + tag + '.json.gz';
      if (base.indexOf('%platform%') >= 0) return base.replace('%platform%', tag);
      return base;
    }
    return 'grit_manifest_' + tag + '.json.gz';
  }
  function setStatus(text){
    try {
      const notice = document.getElementById('status-notice');
      if (notice) { notice.textContent = text; }
      const status = document.getElementById('status');
      if (status) { status.style.visibility = 'visible'; }
    } catch (e) {}
    try { document.title = 'TPS - ' + text; } catch (e) {}
  }

  const ORIG = {};
  const codeMap = new WeakMap();
  const moduleCache = new Map();
  const bglMap = new WeakMap();
  const layoutMap = new WeakMap();
  const pipelineCache = new Map();
  let manifestPromise = null;
  let started = false;
  const MANIFEST_URL = defaultManifest();

  function stable(v) {
    if (v === null || typeof v !== 'object') return v;
    if (Array.isArray(v)) return v.map(stable);
    const o = {};
    for (const k of Object.keys(v).sort()) o[k] = stable(v[k]);
    return o;
  }
  function canon(v) {
    if (v === null || typeof v !== 'object') return v;
    if (Array.isArray(v)) return v.map(canon);
    if (codeMap.has(v)) return { __code: codeMap.get(v) };
    if (layoutMap.has(v)) return { __layout: layoutMap.get(v) };
    if (bglMap.has(v)) return { __bgl: bglMap.get(v) };
    const o = {};
    for (const k of Object.keys(v)) o[k] = canon(v[k]);
    return o;
  }
  function key(desc) { return JSON.stringify(stable(canon(desc))); }

  async function loadManifest() {
    if (manifestPromise) return manifestPromise;
    manifestPromise = (async function(){
      const candidates = [MANIFEST_URL, MANIFEST_URL.replace(/\.gz$/, '')];
      var tag = platformTag();
      var osTag = tag.split('-')[1];
      var brTag = tag.split('-')[0];
      var base = CFG.manifest || '';
      if (brTag === 'chromium') {
        // Chromium-baked manifests are the long-standing format; keep the legacy
        // platform-only fallbacks for Chromium-based browsers.
        if (base && base.endsWith('/')) {
          candidates.push(base + 'grit_manifest_' + osTag + '.json.gz');
          candidates.push(base + 'grit_manifest_' + brTag + '.json.gz');
        }
        candidates.push('grit_manifest_' + osTag + '.json.gz', 'grit_manifest.json.gz', 'grit_manifest.json');
      }
      for (const u of candidates) {
        try {
          const r = await fetch(u, { cache: 'no-store' });
          if (!r.ok) continue;
          var parsed;
          if (u.endsWith('.gz') && typeof DecompressionStream !== 'undefined') {
            const text = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).text();
            console.log('[GRIT-WARMUP] manifest ' + u + ' (' + text.length + ' bytes)');
            parsed = JSON.parse(text);
          } else {
            parsed = await r.json();
          }
          validateManifest(parsed, u);
          return parsed;
        } catch (e) { console.log('[GRIT-WARMUP] manifest ' + u + ' failed: ' + e); }
      }
      throw new Error('no manifest found');
    })();
    return manifestPromise;
  }

  function validateManifest(m, url) {
    var expected = platformTag();
    var meta = m.meta;
    if (meta && meta.tag && meta.tag !== expected) {
      throw new Error('manifest ' + url + ' was baked for ' + meta.tag + ', running on ' + expected);
    }
    if (meta && meta.engine && meta.engine !== 'unknown') {
      var m2 = /Godot Engine v([^ ]+)/.exec(meta.engine);
      if (m2) {
        console.log('[GRIT-WARMUP] manifest engine ' + m2[1]);
      }
    }
  }

  function resolveRefs(rec, ctx) {
    if (rec === null || typeof rec !== 'object') return rec;
    if (Array.isArray(rec)) return rec.map(function(x){ return resolveRefs(x, ctx); });
    if ('__s' in rec) return ctx.shaders[rec.__s];
    if ('__b' in rec) return ctx.bgls[rec.__b];
    if ('__l' in rec) return ctx.layouts[rec.__l];
    const o = {};
    for (const k of Object.keys(rec)) o[k] = resolveRefs(rec[k], ctx);
    return o;
  }

  function installDevicePatches() {
    if (typeof GPUDevice === 'undefined' || !GPUDevice.prototype) { setTimeout(installDevicePatches, 10); return; }
    if (ORIG.rp) return;
    const P = GPUDevice.prototype;
    ORIG.sm = P.createShaderModule;
    P.createShaderModule = function(desc) {
      const code = desc && desc.code !== undefined ? String(desc.code) : '';
      if (moduleCache.has(code)) { const m = moduleCache.get(code); codeMap.set(m, code); return m; }
      const mod = ORIG.sm.call(this, desc);
      codeMap.set(mod, code);
      moduleCache.set(code, mod);
      return mod;
    };
    ORIG.bgl = P.createBindGroupLayout;
    P.createBindGroupLayout = function(desc) {
      const bgl = ORIG.bgl.call(this, desc);
      bglMap.set(bgl, stable(canon(desc)));
      return bgl;
    };
    ORIG.pl = P.createPipelineLayout;
    P.createPipelineLayout = function(desc) {
      const content = stable(desc.bindGroupLayouts.map(function(x){ return x === null || x === undefined ? null : canon(x); }));
      const pl = ORIG.pl.call(this, desc);
      layoutMap.set(pl, content);
      return pl;
    };
    ORIG.rp = P.createRenderPipeline;
    ORIG.rpa = P.createRenderPipelineAsync;
    ORIG.cp = P.createComputePipeline;
    ORIG.cpa = P.createComputePipelineAsync;
    P.createRenderPipeline = function(desc) {
      const k = key(desc);
      if (pipelineCache.has(k)) return pipelineCache.get(k);
      const p = ORIG.rp.call(this, desc);
      pipelineCache.set(k, p);
      return p;
    };
    P.createRenderPipelineAsync = function(desc) {
      const k = key(desc);
      if (pipelineCache.has(k)) return Promise.resolve(pipelineCache.get(k));
      return ORIG.rpa.call(this, desc).then(function(p){ const kk = key(desc); if (!pipelineCache.has(kk)) pipelineCache.set(kk, p); return p; });
    };
    P.createComputePipeline = function(desc) {
      const k = key(desc);
      if (pipelineCache.has(k)) return pipelineCache.get(k);
      const p = ORIG.cp.call(this, desc);
      pipelineCache.set(k, p);
      return p;
    };
    P.createComputePipelineAsync = function(desc) {
      const k = key(desc);
      if (pipelineCache.has(k)) return Promise.resolve(pipelineCache.get(k));
      return ORIG.cpa.call(this, desc).then(function(p){ const kk = key(desc); if (!pipelineCache.has(kk)) pipelineCache.set(kk, p); return p; });
    };
    console.log('[GRIT-WARMUP] device patches installed');
    installAdapter();
  }

  async function replay(device) {
    if (started) return;
    started = true;
    const t0 = performance.now();
    let m;
    try { m = await loadManifest(); } catch (e) { console.log('[GRIT-WARMUP] warm-up skipped: ' + e); return; }
    const total = m.render.length + m.compute.length;
    console.log('[GRIT-WARMUP] ' + m.shaders.length + ' shaders, ' + total + ' pipelines (' + m.render.length + ' render, ' + m.compute.length + ' compute)');
    setStatus('Compiling shaders (warm-up) 0/' + total + '...');
    const ctx = { shaders: [], bgls: [], layouts: [] };
    for (const s of m.shaders) ctx.shaders.push(device.createShaderModule({ code: s.code }));
    for (const b of m.bgls) ctx.bgls.push(device.createBindGroupLayout(b));
    for (const l of m.layouts) ctx.layouts.push(device.createPipelineLayout({ bindGroupLayouts: l.bindGroupLayouts.map(function(i){ return i === null ? null : ctx.bgls[i]; }) }));
    console.log('[GRIT-WARMUP] modules+layouts created at ' + (performance.now() - t0).toFixed(0) + 'ms');
    const keep = [];
    let done = 0;
    function track(p) {
      keep.push(p); done++;
      if (done % 50 === 0) { setStatus('Compiling shaders (warm-up) ' + done + '/' + total + '...'); }
      if (done % 100 === 0) console.log('[GRIT-WARMUP] pipelines ' + done + '/' + total + ' at ' + (performance.now() - t0).toFixed(0) + 'ms');
    }
    const jobs = [];
    for (const r of m.render) { const d = resolveRefs(r, ctx); jobs.push(ORIG.rpa.call(device, d).then(function(p){ pipelineCache.set(key(d), p); track(p); }).catch(function(e){ console.log('[GRIT-WARMUP] render pipeline rejected: ' + e); })); }
    for (const c of m.compute) { const d = resolveRefs(c, ctx); jobs.push(ORIG.cpa.call(device, d).then(function(p){ pipelineCache.set(key(d), p); track(p); }).catch(function(e){ console.log('[GRIT-WARMUP] compute pipeline rejected: ' + e); })); }
    try { await Promise.all(jobs); } catch (e) { console.log('[GRIT-WARMUP] pipeline error: ' + e); }
    window.__grit_warmup_ms = performance.now() - t0;
    console.log('[GRIT-WARMUP] DONE ' + total + ' pipelines in ' + (performance.now() - t0).toFixed(0) + 'ms; cache=' + pipelineCache.size);
    setStatus('Starting engine...');
  }

  function installAdapter() {
    if (typeof GPUAdapter === 'undefined' || !GPUAdapter.prototype) { setTimeout(installAdapter, 10); return; }
    if (GPUAdapter.prototype.__grit_wrapped) return;
    const orig = GPUAdapter.prototype.requestDevice;
    GPUAdapter.prototype.requestDevice = function() {
      const m = mode();
      if (m === 'off') return orig.apply(this, arguments);
      const p = orig.apply(this, arguments);
      if (m === 'background') {
        p.then(function(dev){ replay(dev).catch(function(e){ console.log('[GRIT-WARMUP] replay error: ' + e); }); });
        return p;
      }
      console.log('[GRIT-WARMUP] ' + m + ' mode: delaying engine start until warm-up completes');
      return p.then(function(dev){ return replay(dev).then(function(){ return dev; }, function(err){ console.log('[GRIT-WARMUP] replay failed: ' + err); return dev; }); });
    };
    GPUAdapter.prototype.__grit_wrapped = true;
    console.log('[GRIT-WARMUP] adapter patch installed (mode=' + mode() + ', manifest=' + MANIFEST_URL + ')');
  }
  installDevicePatches();
})();
