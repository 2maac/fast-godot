(function(){
  if (window.__grit_replay_installed) return;
  window.__grit_replay_installed = true;
  const MANIFEST_URL = (window.__GRIT_MANIFEST_URL || '/grit_manifest.json');
  const ORIG = {};
  const codeMap = new WeakMap();     // GPUShaderModule -> WGSL code
  const moduleCache = new Map();     // WGSL code -> GPUShaderModule
  const bglMap = new WeakMap();      // GPUBindGroupLayout -> canonical content
  const layoutMap = new WeakMap();   // GPUPipelineLayout -> canonical content
  const pipelineCache = new Map();   // canonical descriptor -> GPURenderPipeline / GPUComputePipeline
  let manifestPromise = null;
  let started = false;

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
  function getManifest() {
    if (!manifestPromise) manifestPromise = fetch(MANIFEST_URL, { cache: 'no-store' }).then(function(r){ return r.json(); });
    return manifestPromise;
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
    const P = GPUDevice.prototype;
    ORIG.sm = P.createShaderModule;
    P.createShaderModule = function(desc) {
      const code = desc && desc.code !== undefined ? String(desc.code) : '';
      if (moduleCache.has(code)) { const cached = moduleCache.get(code); codeMap.set(cached, code); return cached; }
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
      return ORIG.rpa.call(this, desc).then(function(p){
        const kk = key(desc); if (!pipelineCache.has(kk)) pipelineCache.set(kk, p);
        return p;
      });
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
      return ORIG.cpa.call(this, desc).then(function(p){
        const kk = key(desc); if (!pipelineCache.has(kk)) pipelineCache.set(kk, p);
        return p;
      });
    };
    console.log('[GRIT-WARMUP] device patches installed');
    installAdapter();
  }

  async function replay(device) {
    if (started) return;
    started = true;
    const t0 = performance.now();
    let m;
    try { m = await getManifest(); } catch (e) { console.log('[GRIT-WARMUP] manifest fetch failed: ' + e); return; }
    console.log('[GRIT-WARMUP] manifest loaded at ' + (performance.now() - t0).toFixed(0) + 'ms: ' + m.shaders.length + ' shaders, ' + m.render.length + ' render, ' + m.compute.length + ' compute');
    const ctx = { shaders: [], bgls: [], layouts: [] };
    for (const s of m.shaders) ctx.shaders.push(device.createShaderModule({ code: s.code }));
    for (const b of m.bgls) ctx.bgls.push(device.createBindGroupLayout(b));
    for (const l of m.layouts) ctx.layouts.push(device.createPipelineLayout({ bindGroupLayouts: l.bindGroupLayouts.map(function(i){ return i === null ? null : ctx.bgls[i]; }) }));
    console.log('[GRIT-WARMUP] modules+layouts created at ' + (performance.now() - t0).toFixed(0) + 'ms');
    const total = m.render.length + m.compute.length;
    let done = 0;
    const keep = [];
    function track(p) { keep.push(p); done++; if (done % 100 === 0) console.log('[GRIT-WARMUP] pipelines ' + done + '/' + total + ' at ' + (performance.now() - t0).toFixed(0) + 'ms'); }
    const jobs = [];
    for (const r of m.render) { const d = resolveRefs(r, ctx); jobs.push(ORIG.rpa.call(device, d).then(function(p){ pipelineCache.set(key(d), p); track(p); })); }
    for (const c of m.compute) { const d = resolveRefs(c, ctx); jobs.push(ORIG.cpa.call(device, d).then(function(p){ pipelineCache.set(key(d), p); track(p); })); }
    try { await Promise.all(jobs); } catch (e) { console.log('[GRIT-WARMUP] pipeline error: ' + e); }
    window.__grit_warmup_ms = performance.now() - t0;
    console.log('[GRIT-WARMUP] DONE ' + total + ' pipelines in ' + (performance.now() - t0).toFixed(0) + 'ms; cache=' + pipelineCache.size);
  }

  function installAdapter() {
    if (typeof GPUAdapter === 'undefined' || !GPUAdapter.prototype) { setTimeout(installAdapter, 10); return; }
    const orig = GPUAdapter.prototype.requestDevice;
    GPUAdapter.prototype.requestDevice = function() {
      const block = (window.__GRIT_WARMUP_BLOCK === true) || (location.search.indexOf('warmup_block=1') >= 0);
      const p = orig.apply(this, arguments);
      if (block) {
        console.log('[GRIT-WARMUP] blocking device creation until warm-up completes');
        return p.then(function(dev){
          return replay(dev).then(function(){ return dev; }, function(){ return dev; });
        });
      }
      p.then(function(dev){ replay(dev).catch(function(e){ console.log('[GRIT-WARMUP] replay error: ' + e); }); });
      return p;
    };
    console.log('[GRIT-WARMUP] adapter patch installed');
  }
  installDevicePatches();
})();
