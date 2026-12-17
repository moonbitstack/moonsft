/* Browser demo controller. Every parser verdict, byte span, dtype, canonical
   rewrite and shard lookup is computed by the compiled MoonBit library loaded
   from ../../engine/moonsft.js. This module only moves strings in and out and
   renders the results. */
let M = null;
let state = { rawHex: "", parse: null, roundtrip: null, index: null, query: "" };

const $ = (sel, root) => (root || document).querySelector(sel);
const $$ = (sel, root) => Array.from((root || document).querySelectorAll(sel));
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const zh = () => (document.documentElement.lang || "").toLowerCase().startsWith("zh");

const DEFAULT_MANIFEST = `{
  "metadata": { "total_size": 4096 },
  "weight_map": {
    "model.embed_tokens.weight": "model-00001-of-00002.safetensors",
    "model.layers.0.mlp.up_proj.weight": "model-00002-of-00002.safetensors",
    "model.norm.weight": "model-00002-of-00002.safetensors",
    "lm_head.weight": "model-00002-of-00002.safetensors"
  }
}`;

const CASES = {
  overlap: {
    header: '{"a":{"dtype":"U8","shape":[2],"data_offsets":[0,2]},"b":{"dtype":"U8","shape":[2],"data_offsets":[1,3]}}',
    payload: "010203"
  },
  gap: {
    header: '{"a":{"dtype":"U8","shape":[1],"data_offsets":[0,1]},"b":{"dtype":"U8","shape":[1],"data_offsets":[2,3]}}',
    payload: "010203"
  },
  trailing: {
    header: '{"a":{"dtype":"U8","shape":[1],"data_offsets":[0,1]}}',
    payload: "0102"
  },
  "bad-dtype": {
    header: '{"a":{"dtype":"F128","shape":[1],"data_offsets":[0,16]}}',
    payload: "00000000000000000000000000000000"
  },
  overflow: {
    header: '{"a":{"dtype":"F32","shape":[1000000,1000000],"data_offsets":[0,1]}}',
    payload: "00"
  },
  "bad-meta": {
    header: '{"__metadata__":{"ver":1},"a":{"dtype":"U8","shape":[1],"data_offsets":[0,1]}}',
    payload: "01"
  },
  mismatch: {
    header: '{"a":{"dtype":"U8","shape":[2],"data_offsets":[0,2]}}',
    payload: "01"
  }
};

const TXT = {
  en: {
    accepted: "ACCEPTED",
    refused: "REFUSED",
    exceeded: "EXCEEDED",
    valid: (n) => `Valid Safetensors container · ${n} tensor${n === 1 ? "" : "s"}`,
    noTensor: "No tensor view could be created.",
    zero: "Zero tensors in this container.",
    noMeta: "No __metadata__ entries",
    metaNA: "Metadata unavailable",
    rtNot: "not run",
    rtSame: "CANONICAL · BYTE-IDENTICAL",
    rtRes: "RE-SERIALIZED · CANONICAL",
    rtBad: "REFUSED",
    qEmpty: "type a tensor name",
    qMissing: "not present in weight_map",
    slabsEmpty: "No tensor slice to cast",
    loading: "Loading the compiled MoonBit engine…",
    engineError: "The compiled engine could not be loaded. Serve this page over HTTP with docs/engine/moonsft.js built.",
    tensorAria: (name, s, e) => `${name}: bytes ${s} to ${e}`
  },
  zh: {
    accepted: "通过",
    refused: "已拒绝",
    exceeded: "已超限",
    valid: (n) => `有效的 Safetensors 容器 · ${n} 个张量`,
    noTensor: "无法创建张量视图。",
    zero: "容器内没有张量。",
    noMeta: "没有 __metadata__ 条目",
    metaNA: "元数据不可用",
    rtNot: "未运行",
    rtSame: "规范输出 · 逐字节一致",
    rtRes: "已重新规范化",
    rtBad: "已拒绝",
    qEmpty: "输入张量名称",
    qMissing: "不在 weight_map 中",
    slabsEmpty: "没有可铸出的张量切片",
    loading: "正在加载编译后的 MoonBit 引擎…",
    engineError: "无法加载编译产物。请通过 HTTP 提供本页，并确认 docs/engine/moonsft.js 已构建。",
    tensorAria: (name, s, e) => `${name}：字节 ${s} 到 ${e}`
  }
};
const t = () => TXT[zh() ? "zh" : "en"];

function refreshTrace() {
  if (typeof window.moonsftRefreshTensorTrace === "function") window.moonsftRefreshTensorTrace();
}

function errorKindLabel(kind) {
  if (kind === "Exceeded") return t().exceeded;
  if (kind === "Refused") return t().refused;
  return String(kind || t().refused).toUpperCase();
}

function setInputs(header, payload, pad) {
  $$("[data-header]").forEach((el) => { el.value = header; });
  $$("[data-payload]").forEach((el) => { el.value = payload; });
  $$("[data-pad]").forEach((el) => { el.checked = !!pad; });
}

function renderCorePlane(host, p) {
  if (!host) return;
  if (!p.ok || !p.tensors || !p.tensors.length) {
    host.innerHTML = `<div class="core-empty">${esc(t().noTensor)} ${esc(p.error || "")}</div>`;
    return;
  }
  const total = Math.max(p.data_len || 1, 1);
  const cells = 14;
  host.innerHTML = p.tensors.map((tensor) => {
    const lit = new Set();
    for (let i = 0; i < cells; i++) {
      const c0 = i * total / cells;
      const c1 = (i + 1) * total / cells;
      if (c0 < tensor.end && c1 > tensor.start) lit.add(i);
    }
    let rings = "";
    for (let i = 0; i < cells; i++) {
      rings += `<span class="core${lit.has(i) ? " on" : ""}" aria-hidden="true"></span>`;
    }
    return `<div class="core-row" data-tensor="${esc(tensor.name)}" tabindex="0" role="button" aria-label="${esc(t().tensorAria(tensor.name, tensor.start, tensor.end))}">
      <span class="core-name">${esc(tensor.name)}</span>
      <span class="core-meta">${esc(tensor.dtype)} · [${tensor.shape.join("×")}]</span>
      <span class="core-span">${tensor.start}…${tensor.end} B</span>
      <span class="core-cells" aria-hidden="true">${rings}</span>
    </div>`;
  }).join("");
}

function renderLiveSlabs(p) {
  const host = $("[data-live-slabs]");
  if (!host) return;
  if (!p.ok || !p.tensors.length) {
    host.innerHTML = `<div class="slab slab-empty" role="note"><span class="tag">${esc(t().slabsEmpty)}<small>${esc(p.error || "")}</small></span></div>`;
    return;
  }
  const maxBytes = Math.max(...p.tensors.map((x) => x.bytes), 1);
  const rots = [-4, -2.5, -3.5, -2];
  const offsets = [-6, 10, -8, 12];
  host.innerHTML = p.tensors.map((tensor, i) => {
    const width = 70 + Math.round((tensor.bytes / maxBytes) * 24);
    return `<div class="slab" data-tensor="${esc(tensor.name)}" tabindex="0" style="--w:${width}%;--rot:${rots[i % 4]}deg;--x:${offsets[i % 4]}px">
      <span class="tag">${esc(tensor.name)}<small>${esc(tensor.dtype)} · [${tensor.shape.join("×")}] · ${tensor.bytes} B</small></span>
      <span class="dt">${esc(tensor.dtype)}</span>
      <span class="span">${tensor.start}…${tensor.end}</span>
    </div>`;
  }).join("");
}

function renderParse(p) {
  state.parse = p;
  const ok = !!p.ok;
  $$("[data-result-status]").forEach((el) => {
    el.classList.toggle("is-ok", ok);
    el.classList.toggle("is-bad", !ok);
    const label = ok ? t().accepted : errorKindLabel(p.error_kind);
    const msg = ok ? t().valid(p.tensors.length) : (p.error || "");
    el.innerHTML = `<span class="verdict-dot" aria-hidden="true"></span><strong>${esc(label)}</strong><span class="verdict-msg">${esc(msg)}</span>`;
  });
  const set = (key, val) => $$(`[data-stat="${key}"]`).forEach((el) => { el.textContent = val; });
  set("header_len", p.header_len != null ? p.header_len + " B" : "—");
  set("data_len", p.data_len != null ? p.data_len + " B" : "—");
  set("tensor_count", ok ? String(p.tensors.length) : "—");
  set("header_aligned", p.header_len != null ? (p.header_aligned ? "8-byte aligned" : "unaligned") : "—");
  $$("[data-stat='header_aligned']").forEach((el) => {
    el.classList.toggle("is-bad", p.header_len != null && !p.header_aligned);
  });
  const tensorsEl = $("[data-tensors]");
  if (tensorsEl) {
    if (!ok) {
      tensorsEl.innerHTML = `<div class="tensor-empty"><span class="empty-mark">×</span><span>${esc(t().noTensor)} ${esc(p.error)}</span></div>`;
    } else if (!p.tensors.length) {
      tensorsEl.innerHTML = `<div class="tensor-empty"><span class="empty-mark">∅</span><span>${esc(t().zero)}</span></div>`;
    } else {
      tensorsEl.innerHTML = p.tensors.map((tensor) => `
        <div class="tensor-row" data-tensor="${esc(tensor.name)}" data-dtype="${esc(tensor.dtype)}" tabindex="0">
          <span class="tensor-cell tensor-name" data-cell="name">${esc(tensor.name)}</span>
          <span class="tensor-cell tensor-dtype" data-cell="dtype">${esc(tensor.dtype)}</span>
          <span class="tensor-cell tensor-shape" data-cell="shape">[${tensor.shape.join(" × ")}]</span>
          <span class="tensor-cell tensor-bytes" data-cell="bytes">${tensor.bytes} B</span>
          <span class="tensor-cell tensor-span" data-cell="span">${tensor.start}…${tensor.end}</span>
          <span class="tensor-cell tensor-preview" data-cell="preview">${esc(tensor.preview)}${tensor.bytes > 8 ? "…" : ""}</span>
        </div>`).join("");
    }
  }
  const metaEl = $("[data-metadata]");
  if (metaEl) {
    const entries = ok ? Object.entries(p.metadata || {}) : [];
    metaEl.innerHTML = entries.length
      ? entries.map(([k, v]) => `<span class="meta-chip"><b>${esc(k)}</b><span>${esc(v)}</span></span>`).join("")
      : `<span class="meta-empty">${esc(ok ? t().noMeta : t().metaNA)}</span>`;
  }
  const coreLive = $('[data-core-plane="live"]');
  if (coreLive) renderCorePlane(coreLive, p);
  renderLiveSlabs(p);
  refreshTrace();
}

function clearRoundtrip() {
  state.roundtrip = null;
  $$("[data-roundtrip-state]").forEach((el) => { el.classList.remove("is-ok", "is-bad"); el.textContent = t().rtNot; });
  $$("[data-raw-output]").forEach((el) => { el.textContent = "—"; });
  $$("[data-roundtrip-header]").forEach((el) => { el.textContent = "—"; });
  $$("[data-roundtrip-count]").forEach((el) => { el.textContent = "—"; });
}

function renderRoundtrip(r) {
  state.roundtrip = r;
  $$("[data-roundtrip-state]").forEach((el) => {
    el.classList.toggle("is-ok", !!r.ok);
    el.classList.toggle("is-bad", !r.ok);
    el.textContent = r.ok ? (r.same_bytes ? t().rtSame : t().rtRes) : t().rtBad;
  });
  $$("[data-roundtrip-header]").forEach((el) => { el.textContent = r.ok ? r.canonical_header_len + " B" : "—"; });
  $$("[data-raw-output]").forEach((el) => {
    el.textContent = r.ok ? r.canonical_hex : (r.error || "round-trip failed");
  });
  $$("[data-roundtrip-count]").forEach((el) => { el.textContent = r.ok ? String(r.tensor_count) : "—"; });
}

function readSample(kind) {
  const s = JSON.parse(M.sft_sample(kind));
  if (!s.ok) return;
  setInputs(s.header_json.trim(), s.payload_hex, true);
  state.rawHex = s.raw_hex;
  renderParse(JSON.parse(M.sft_parse(s.raw_hex)));
  clearRoundtrip();
  $$("[data-case]").forEach((b) => b.classList.remove("is-active"));
  $$("[data-sample]").forEach((b) => b.classList.toggle("is-active", b.dataset.sample === kind));
}

function buildAndParse() {
  if (!M) return;
  const headerEl = $("[data-header]");
  const payloadEl = $("[data-payload]");
  if (!headerEl || !payloadEl) return;
  const header = headerEl.value;
  const payload = payloadEl.value.replace(/\s+/g, "");
  const padEl = $("[data-pad]");
  const pad = padEl ? (padEl.checked ? "true" : "false") : "true";
  const built = JSON.parse(M.sft_build(header, payload, pad));
  if (!built.ok) {
    state.rawHex = "";
    renderParse({ ok: false, error_kind: "Refused", error: built.error });
    return;
  }
  state.rawHex = built.raw_hex;
  renderParse(JSON.parse(M.sft_parse(built.raw_hex)));
  clearRoundtrip();
}

function runRoundtrip() {
  if (!M) return;
  if (!state.rawHex) {
    buildAndParse();
    if (!state.rawHex) return;
  }
  renderRoundtrip(JSON.parse(M.sft_roundtrip(state.rawHex)));
}

function renderIndex(r) {
  state.index = r;
  const errEl = $("[data-shard-error]");
  if (errEl) {
    errEl.textContent = r.ok ? "" : `${r.error_kind}: ${r.error}`;
    errEl.classList.toggle("is-visible", !r.ok);
  }
  const panel = $("[data-shard-result]");
  if (panel) panel.classList.toggle("is-empty", !r.ok);
  if (!r.ok) {
    $$("[data-shard-list]").forEach((el) => { el.innerHTML = ""; });
    $$("[data-shard-entries]").forEach((el) => { el.innerHTML = ""; });
    $$("[data-query-result]").forEach((el) => { el.classList.remove("is-ok", "is-bad"); el.textContent = t().qEmpty; });
    return;
  }
  $$("[data-shard-total]").forEach((el) => { el.textContent = r.total_size == null ? "—" : r.total_size; });
  $$("[data-shard-count]").forEach((el) => { el.textContent = String(r.shards.length); });
  $$("[data-shard-tensor-count]").forEach((el) => { el.textContent = String(r.tensor_count); });
  $$("[data-shard-list]").forEach((el) => {
    el.innerHTML = r.shards.map((s) => `<span class="shard-chip" data-shard="${esc(s)}"><b>${esc(s)}</b><em>${r.shard_counts[s]}</em></span>`).join("");
  });
  $$("[data-shard-entries]").forEach((el) => {
    el.innerHTML = r.entries.map((e) => `<div class="shard-row"><span class="shard-cell shard-tensor">${esc(e.tensor)}</span><span class="shard-cell shard-file">${esc(e.shard)}</span></div>`).join("");
  });
  $$("[data-query-result]").forEach((el) => {
    el.classList.remove("is-ok", "is-bad");
    if (!r.query) {
      el.textContent = t().qEmpty;
    } else if (r.query_result) {
      el.textContent = r.query_result;
      el.classList.add("is-ok");
    } else {
      el.textContent = t().qMissing;
      el.classList.add("is-bad");
    }
  });
}

function runIndex() {
  if (!M) return;
  const manifestEl = $("[data-manifest]");
  if (!manifestEl) return;
  const queryEl = $("[data-query]");
  const text = manifestEl.value;
  const query = queryEl ? queryEl.value.trim() : "";
  state.query = query;
  renderIndex(JSON.parse(M.sft_index(text, query)));
}

function initDtypes() {
  const rows = JSON.parse(M.sft_dtypes(""));
  $$("[data-dtype-count]").forEach((el) => { el.textContent = String(rows.length); });
  $$("[data-dtype-grid]").forEach((el) => {
    el.innerHTML = rows.map((d) => `<span class="dtype-chip" data-code="${esc(d.code)}" title="${esc(d.code)} · ${d.bytes} byte${d.bytes === 1 ? "" : "s"}">${esc(d.code)}<em>${d.bytes}B</em></span>`).join("");
  });
  $$("[data-dtype-table]").forEach((el) => {
    el.innerHTML = rows.map((d) => `<div class="dtype-row"><span class="dtype-code">${esc(d.code)}</span><span class="dtype-width">${d.bytes} byte${d.bytes === 1 ? "" : "s"}</span><span class="dtype-round">${d.roundtrip ? "round-trips" : "mismatch"}</span></div>`).join("");
  });
}

function bind() {
  $$("[data-sample]").forEach((el) => el.addEventListener("click", () => {
    const kind = el.dataset.sample || "model";
    if (el.tagName === "A") el.preventDefault();
    readSample(kind);
  }));
  $$("[data-case]").forEach((el) => el.addEventListener("click", () => {
    const c = CASES[el.dataset.case];
    if (!c) return;
    setInputs(c.header, c.payload, true);
    buildAndParse();
    $$("[data-case]").forEach((b) => b.classList.toggle("is-active", b === el));
    $$("[data-sample]").forEach((b) => b.classList.remove("is-active"));
  }));
  $$("[data-run='build']").forEach((el) => el.addEventListener("click", buildAndParse));
  $$("[data-run='roundtrip']").forEach((el) => el.addEventListener("click", runRoundtrip));
  $$("[data-run='index']").forEach((el) => el.addEventListener("click", runIndex));
  $$("[data-header], [data-payload]").forEach((el) => {
    el.addEventListener("input", () => clearRoundtrip());
  });
  $$("[data-query]").forEach((el) => el.addEventListener("keydown", (ev) => {
    if (ev.key === "Enter") { ev.preventDefault(); runIndex(); }
  }));
  $$("[data-manifest]").forEach((el) => { if (!el.value.trim()) el.value = DEFAULT_MANIFEST; });
}

function boot() {
  bind();
  initDtypes();
  const sampleHost = $('[data-core-plane="sample"]');
  if (sampleHost) {
    const sample = JSON.parse(M.sft_sample("model"));
    if (sample.ok) renderCorePlane(sampleHost, JSON.parse(M.sft_parse(sample.raw_hex)));
  }
  readSample("model");
  runIndex();
  if (state.parse) renderParse(state.parse);
}

window.moonsftAfterLang = function () {
  if (!M) return;
  if (state.parse) renderParse(state.parse);
  if (state.roundtrip) renderRoundtrip(state.roundtrip);
  else clearRoundtrip();
  if (state.index) renderIndex(state.index);
  else runIndex();
  if (state.index == null) runIndex();
};

(async function start() {
  $$("[data-result-status]").forEach((el) => { el.textContent = TXT.en.loading; });
  try {
    M = await import("../../engine/moonsft.js");
  } catch (err) {
    console.warn("moonsft engine unavailable:", err);
    $$("[data-result-status]").forEach((el) => {
      el.classList.remove("is-ok");
      el.classList.add("is-bad");
      el.innerHTML = `<span class="verdict-dot" aria-hidden="true"></span><strong>${esc(zh() ? TXT.zh.exceeded : "ENGINE")}</strong><span class="verdict-msg">${esc(zh() ? TXT.zh.engineError : TXT.en.engineError)}</span>`;
    });
    $$("[data-live-slabs]").forEach((el) => { el.innerHTML = `<div class="slab slab-empty"><span class="tag">${esc(zh() ? TXT.zh.engineError : TXT.en.engineError)}</span></div>`; });
    return;
  }
  boot();
})();
