#!/usr/bin/env python3
"""Generate docs/api.html from pkg.generated.mbti files and /// doc comments.

Deterministic: sorted output, LF newlines, no timestamps. CI re-runs this and
requires `git diff --exit-code docs/api.html` to be empty.
"""
import html
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ROOT_MBTI = ROOT / "src" / "pkg.generated.mbti"
LAWS_MBTI = ROOT / "src" / "laws" / "pkg.generated.mbti"
ROOT_SOURCES = [ROOT / "src" / n for n in ["dtype.mbt", "error.mbt", "safetensors.mbt", "shard.mbt"]]
LAWS_SOURCES = [ROOT / "src" / "laws" / "laws.mbt"]
OUT = ROOT / "docs" / "api.html"

FAVICON = "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Cdefs%3E%3ClinearGradient id='g' x1='10' y1='55' x2='55' y2='9' gradientUnits='userSpaceOnUse'%3E%3Cstop offset='0' stop-color='%232ec5f4'/%3E%3Cstop offset='.36' stop-color='%238b7bf7'/%3E%3Cstop offset='.68' stop-color='%23ff8fb7'/%3E%3Cstop offset='1' stop-color='%23ffb18c'/%3E%3C/linearGradient%3E%3C/defs%3E%3Cpath d='M11.5 44.5C11.5 25.5 24.5 15.8 37.2 18.4C50.8 21.2 52 36.4 40.9 40.5C28.4 45 15.8 39 17.2 29.1C18.6 19.6 35.6 13.2 48.7 26.6' stroke='url(%23g)' stroke-width='5.2' stroke-linecap='round' stroke-linejoin='round' fill='none'/%3E%3C/svg%3E"
BOOT = "<script>\n(function(){try{var r=document.documentElement,s=sessionStorage,g=function(k){try{return s.getItem(k)}catch(e){return null}},c=g('moonsft.theme')||'system',tz=g('moonsft.tz')||'',dark=false;if(c==='dark')dark=true;else if(c==='light')dark=false;else if(c==='scheduled'){var h;try{var p=new Intl.DateTimeFormat('en-US',{timeZone:tz||undefined,hour:'2-digit',hourCycle:'h23'}).formatToParts(new Date());h=+((p.filter(function(x){return x.type==='hour'})[0]||{}).value||0)}catch(e){h=new Date().getHours()}dark=!(h>=7&&h<19)}else dark=!!(window.matchMedia&&matchMedia('(prefers-color-scheme: dark)').matches);r.setAttribute('data-theme',dark?'dark':'light');r.setAttribute('data-theme-choice',c);r.style.colorScheme=dark?'dark':'light';var l=g('moonsft.lang'),zh=l==='zh'||(!l&&((navigator.languages&&navigator.languages[0]||navigator.language||'en').toLowerCase().indexOf('zh')===0));r.setAttribute('lang',zh?'zh-CN':'en');}catch(e){r.setAttribute('data-theme','light')}})();\n</script>"
GITHUB_ICON = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 .5C5.73.5.5 5.73.5 12a11.5 11.5 0 0 0 7.86 10.92c.58.1.79-.25.79-.56v-2c-3.2.7-3.88-1.37-3.88-1.37-.53-1.34-1.3-1.7-1.3-1.7-1.06-.72.08-.71.08-.71 1.17.08 1.79 1.2 1.79 1.2 1.04 1.79 2.73 1.27 3.4.97.1-.76.41-1.27.74-1.56-2.55-.29-5.23-1.28-5.23-5.7 0-1.26.45-2.29 1.19-3.1-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.18 1.18a11 11 0 0 1 5.8 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.84 1.19 3.1 0 4.43-2.69 5.41-5.25 5.69.42.36.79 1.08.79 2.18v3.23c0 .31.21.67.8.56A11.5 11.5 0 0 0 23.5 12C23.5 5.73 18.27.5 12 .5Z"/></svg>'
HEADER = '<header class="site-header">\n  <div class="wrap top-inner">\n    <a class="brand" href="index.html" aria-label="moonsft home">\n      <svg viewBox="0 0 64 64" fill="none" aria-hidden="true">\n  <defs>\n    <linearGradient id="sft-nav" x1="10" y1="55" x2="55" y2="9" gradientUnits="userSpaceOnUse">\n      <stop offset="0" stop-color="#2ec5f4"/><stop offset=".36" stop-color="#8b7bf7"/><stop offset=".68" stop-color="#ff8fb7"/><stop offset="1" stop-color="#ffb18c"/>\n    </linearGradient>\n  </defs>\n  <path d="M11.5 44.5C11.5 25.5 24.5 15.8 37.2 18.4C50.8 21.2 52 36.4 40.9 40.5C28.4 45 15.8 39 17.2 29.1C18.6 19.6 35.6 13.2 48.7 26.6" stroke="url(#sft-nav)" stroke-width="5.2" stroke-linecap="round" stroke-linejoin="round"/>\n  <path d="M14 43.3C14.4 27.2 25.7 18.4 36.9 20.6C48 22.9 49.1 35 40 38.2C29.4 41.9 18.4 37.3 19.4 29.1C20.3 21.6 35.4 16.2 46.7 27.5" stroke="#fff" stroke-opacity=".75" stroke-width="1.5" stroke-linecap="round"/>\n</svg>\n      <span class="word">moonsft</span>\n      <span class="sub" data-zh="Safetensors · MoonBit">Safetensors · MoonBit</span>\n    </a>\n    <nav class="nav" aria-label="Main">\n      <a href="index.html" data-nav="home" data-zh="主页">Home</a>\n      <a href="guide.html" data-nav="guide" data-zh="指南">Guide</a>\n      <a href="api.html" data-nav="api" data-zh="API" aria-current="page">API</a>\n      <a href="showcase.html" data-nav="showcase" data-zh="展示">Showcase</a>\n      <a class="gh" href="https://github.com/moonbitstack/moonsft" title="GitHub repository" aria-label="GitHub repository" data-zh-title="GitHub 仓库"><svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 .5C5.73.5.5 5.73.5 12a11.5 11.5 0 0 0 7.86 10.92c.58.1.79-.25.79-.56v-2c-3.2.7-3.88-1.37-3.88-1.37-.53-1.34-1.3-1.7-1.3-1.7-1.06-.72.08-.71.08-.71 1.17.08 1.79 1.2 1.79 1.2 1.04 1.79 2.73 1.27 3.4.97.1-.76.41-1.27.74-1.56-2.55-.29-5.23-1.28-5.23-5.7 0-1.26.45-2.29 1.19-3.1-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.18 1.18a11 11 0 0 1 5.8 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.84 1.19 3.1 0 4.43-2.69 5.41-5.25 5.69.42.36.79 1.08.79 2.18v3.23c0 .31.21.67.8.56A11.5 11.5 0 0 0 23.5 12C23.5 5.73 18.27.5 12 .5Z"/></svg></a>\n    </nav>\n    <div class="header-tools">\n      <div class="theme-wrap">\n        <button type="button" class="glass-chip" data-theme-trigger aria-expanded="false" aria-controls="theme-drawer" aria-label="Theme: System">\n          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="4.2"/><path d="M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.3 5.3l1.6 1.6M17.1 17.1l1.6 1.6M18.7 5.3l-1.6 1.6M6.9 17.1l-1.6 1.6"/></svg>\n          <span data-theme-current>System</span>\n        </button>\n        <div class="theme-drawer" id="theme-drawer" data-theme-drawer hidden>\n          <p class="drawer-title" data-zh="显示主题">Display theme</p>\n          <div class="theme-options" role="group" aria-label="Theme">\n            <button type="button" class="theme-opt" data-theme-opt="system"><b data-zh="跟随系统">System</b><span data-zh="跟随设备外观">Follow device</span></button>\n            <button type="button" class="theme-opt" data-theme-opt="light"><b data-zh="浅色">Light</b><span data-zh="明亮纸面">Bright paper</span></button>\n            <button type="button" class="theme-opt" data-theme-opt="dark"><b data-zh="深色">Dark</b><span data-zh="深墨展柜">Ink gallery</span></button>\n            <button type="button" class="theme-opt" data-theme-opt="scheduled"><b data-zh="定时 07–19">Scheduled</b><span data-zh="07:00–19:00 浅色">07:00–19:00 light</span></button>\n          </div>\n          <div class="tz-block">\n            <label for="tz-input" data-zh="定时模式的 IANA 时区">IANA time zone for scheduled mode</label>\n            <input id="tz-input" type="text" data-tz-input spellcheck="false" autocomplete="off" placeholder="Asia/Shanghai" aria-label="IANA time zone">\n            <p class="tz-status" data-tz-status role="status"></p>\n          </div>\n          <p class="drawer-note" data-zh="首次访问跟随系统浅色或深色；手动选择保存在本次会话。定时模式在所选时区 07:00–19:00 使用浅色主题。">First visit follows the system light or dark preference; manual choices last for this session. Scheduled mode is light from 07:00 to 19:00 in the chosen zone.</p>\n        </div>\n      </div>\n      <div class="lang-switch" role="group" aria-label="Language">\n        <button type="button" data-lang="en" aria-pressed="true">EN</button>\n        <button type="button" data-lang="zh" aria-pressed="false">中文</button>\n      </div>\n    </div>\n  </div>\n</header>'
FOOTER = '<footer class="site-footer">\n  <div class="wrap foot-inner">\n    <div>\n      <div class="foot-links">\n        <a href="index.html" data-zh="主页">Homepage</a>\n        <a href="guide.html" data-zh="指南">Guide</a>\n        <a href="api.html" data-zh="API 参考">API reference</a>\n        <a href="showcase.html" data-zh="展示页">Showcase</a>\n        <a href="https://github.com/moonbitstack/moonsft">GitHub repository</a>\n        <a href="https://mooncakes.io/docs/moonbitstack/moonsft">mooncakes</a>\n      </div>\n      <div class="foot-legal">Apache-2.0 · moonsft for MoonBit · <span data-zh="零拷贝 Safetensors 容器与分片索引">zero-copy Safetensors container and shard index</span></div>\n    </div>\n    <div class="foot-brand">\n      <svg viewBox="0 0 64 64" fill="none" aria-hidden="true">\n  <path d="M11.5 44.5C11.5 25.5 24.5 15.8 37.2 18.4C50.8 21.2 52 36.4 40.9 40.5C28.4 45 15.8 39 17.2 29.1C18.6 19.6 35.6 13.2 48.7 26.6" stroke="currentColor" stroke-width="4.4" stroke-linecap="round" stroke-linejoin="round"/>\n</svg>\n      <span data-zh="一次铸成，透光读取。">Cast once. Refract forever.</span>\n    </div>\n  </div>\n</footer>'


def clean_doc(lines):
    out = []
    for raw in lines:
        line = raw.rstrip("\r\n")
        stripped = line.strip()
        if stripped == "///|":
            continue
        if stripped.startswith("///"):
            text = re.sub(r"^\s*///\|? ?", "", line)
            out.append(text.rstrip())
    while out and not out[0].strip():
        out.pop(0)
    while out and not out[-1].strip():
        out.pop()
    return "\n".join(out)


def parse_sources(paths):
    """Collect doc comments keyed by item name, Type::method, Type.variant."""
    docs = {}
    variants = {}
    fields = {}
    for path in paths:
        if not path.exists():
            continue
        lines = path.read_text(encoding="utf-8").splitlines()
        buf = []
        current_type = None
        current_kind = None
        for line in lines:
            stripped = line.strip()
            if stripped == "///|":
                buf = []
                continue
            if stripped.startswith("///"):
                buf.append(line)
                continue
            if not stripped or stripped.startswith("//") or stripped.startswith("#"):
                continue
            if current_type is not None:
                if stripped == "}":
                    current_type = None
                    current_kind = None
                    buf = []
                    continue
                if current_kind in ("enum", "suberror"):
                    m = re.match(r"^([A-Za-z0-9_]+)(\s*\(.*\))?\s*,?$", stripped)
                    if m:
                        if buf:
                            variants[(current_type, m.group(1))] = clean_doc(buf)
                        buf = []
                        continue
                elif current_kind == "struct":
                    m = re.match(r"^([A-Za-z0-9_]+)\s*:\s*", stripped)
                    if m:
                        if buf:
                            fields[(current_type, m.group(1))] = clean_doc(buf)
                        buf = []
                        continue
            key = None
            block_kind = None
            block_name = None
            m = re.match(r"pub\s+fn\s+(\w+)::(\w+)", stripped)
            if m:
                key = f"{m.group(1)}::{m.group(2)}"
            else:
                m = re.match(r"pub\s+fn\s+(\w+)", stripped)
                if m:
                    key = m.group(1)
                else:
                    m = re.match(r"pub\(all\)\s+struct\s+(\w+)\s*\{", stripped)
                    if m:
                        key = block_name = m.group(1)
                        block_kind = "struct"
                    else:
                        m = re.match(r"pub\s+struct\s+(\w+)\s*\{", stripped)
                        if m:
                            key = block_name = m.group(1)
                            block_kind = "struct"
                        else:
                            m = re.match(r"(?:pub\(all\)\s+)?enum\s+(\w+)\s*\{", stripped)
                            if m:
                                key = block_name = m.group(1)
                                block_kind = "enum"
                            else:
                                m = re.match(r"(?:pub\(all\)\s+)?suberror\s+(\w+)\s*\{", stripped)
                                if m:
                                    key = block_name = m.group(1)
                                    block_kind = "suberror"
                                else:
                                    m = re.match(r"pub\s+let\s+(\w+)", stripped)
                                    if m:
                                        key = m.group(1)
            if key and buf:
                docs[key] = clean_doc(buf)
            buf = []
            if block_name:
                current_type = block_name
                current_kind = block_kind
    return docs, variants, fields


def parse_mbti(path):
    """Return an ordered package dict with values, types and methods."""
    values = []
    types = {}
    type_order = []
    lines = path.read_text(encoding="utf-8").splitlines()
    i = 0
    block = None
    while i < len(lines):
        raw = lines[i]
        s = raw.strip()
        i += 1
        if not s or s.startswith("//") or s.startswith("import") or s.startswith("package"):
            continue
        if block is not None:
            if s == "}":
                block = None
                continue
            if block["kind"] in ("enum", "suberror"):
                m = re.match(r"^([A-Za-z0-9_]+.*)$", s)
                if m:
                    block["members"].append(s)
                continue
            if block["kind"] == "struct":
                m = re.match(r"^([A-Za-z0-9_]+)\s*:\s*(.+)$", s)
                if m:
                    block["members"].append((m.group(1), m.group(2).strip()))
                continue
            if block["kind"] == "trait":
                block["members"].append(s)
                continue
        if s in ("{", "}"):
            continue
        m = re.match(r"pub\(all\)\s+enum\s+(\w+)\s*\{", s)
        if m:
            block = {"kind": "enum", "name": m.group(1), "all": True, "members": [], "methods": [], "impls": []}
            types[block["name"]] = block
            type_order.append(block["name"])
            continue
        m = re.match(r"pub\(all\)\s+suberror\s+(\w+)\s*\{", s)
        if m:
            block = {"kind": "suberror", "name": m.group(1), "all": True, "members": [], "methods": [], "impls": []}
            types[block["name"]] = block
            type_order.append(block["name"])
            continue
        m = re.match(r"pub\(all\)\s+struct\s+(\w+)\s*\{", s)
        if m:
            block = {"kind": "struct", "name": m.group(1), "all": True, "members": [], "methods": [], "impls": []}
            types[block["name"]] = block
            type_order.append(block["name"])
            continue
        m = re.match(r"pub\s+struct\s+(\w+)\s*\{", s)
        if m:
            block = {"kind": "struct", "name": m.group(1), "all": False, "members": [], "methods": [], "impls": []}
            types[block["name"]] = block
            type_order.append(block["name"])
            continue
        m = re.match(r"pub\(open\)\s+trait\s+(\w+)\s*\{", s)
        if m:
            block = {"kind": "trait", "name": m.group(1), "all": False, "members": [], "methods": [], "impls": []}
            types[block["name"]] = block
            type_order.append(block["name"])
            continue
        m = re.match(r"pub\s+fn\s+(\w+)::(\w+)(.*)$", s)
        if m:
            owner, method, rest = m.group(1), m.group(2), m.group(3)
            if owner not in types:
                raise SystemExit(f"{path}: method {owner}::{method} belongs to an unknown type")
            types[owner]["methods"].append({"name": method, "sig": s})
            continue
        m = re.match(r"pub\s+fn\s+(\w+)(.*)$", s)
        if m:
            values.append({"name": m.group(1), "sig": s})
            continue
        m = re.match(r"pub\s+let\s+(\w+)(.*)$", s)
        if m:
            values.append({"name": m.group(1), "sig": s})
            continue
        m = re.match(r"pub\s+impl\s+(.*)$", s)
        if m:
            im = re.search(r"for\s+(\w+)", m.group(1))
            if im and im.group(1) in types:
                types[im.group(1)]["impls"].append(s)
            continue
        if s.startswith("pub "):
            raise SystemExit(f"{path}: unparsed public declaration: {s}")
    for t in types.values():
        t["methods"].sort(key=lambda x: x["name"])
    values.sort(key=lambda x: x["name"])
    ordered_types = [types[name] for name in sorted(types)]
    return {"values": values, "types": ordered_types}


def parse_all():
    root_src_docs, root_variants, root_fields = parse_sources(ROOT_SOURCES)
    laws_docs, laws_variants, laws_fields = parse_sources(LAWS_SOURCES)
    packages = [
        {
            "name": "moonbitstack/moonsft",
            "mbti": ROOT_MBTI,
            "docs": root_src_docs,
            "variants": root_variants,
            "fields": root_fields,
        },
        {
            "name": "moonbitstack/moonsft/laws",
            "mbti": LAWS_MBTI,
            "docs": laws_docs,
            "variants": laws_variants,
            "fields": laws_fields,
        },
    ]
    for pkg in packages:
        pkg.update(parse_mbti(pkg["mbti"]))
    return packages


def esc(text):
    return html.escape(text, quote=False)


def inline(text):
    parts = text.split("`")
    out = []
    for idx, part in enumerate(parts):
        if idx % 2 == 1:
            out.append(f"<code>{esc(part)}</code>")
        else:
            out.append(esc(part))
    return "".join(out)


def render_prose(text):
    blocks = [b.strip() for b in re.split(r"\n\s*\n", text.strip()) if b.strip()]
    parts = []
    for block in blocks:
        folded = re.sub(r"\s*\n\s*", " ", block)
        parts.append(f"<p>{inline(folded)}</p>")
    return "\n".join(parts)


def render_doc(text):
    if not text or not text.strip():
        return ""
    fence = re.compile(r"```([^\n]*)\n(.*?)```", re.S)
    out = []
    pos = 0
    for m in fence.finditer(text):
        before = text[pos:m.start()]
        if before.strip():
            out.append(render_prose(before))
        info = m.group(1).strip().split()
        lang = (info[0] if info else "mbt").lower()
        body = m.group(2).rstrip("\n")
        datalang = "mbt" if lang in ("mbt", "moonbit", "moonbitcheck") else lang
        label = "example" if datalang == "mbt" else lang
        out.append(
            '<div class="codecard"><div class="code-head"><b>' + esc(label) + '</b><span>'
            + esc("moonbit" if datalang == "mbt" else lang)
            + '</span></div><pre data-lang="' + esc(datalang) + '">' + esc(body) + "</pre></div>"
        )
        pos = m.end()
    tail = text[pos:]
    if tail.strip():
        out.append(render_prose(tail))
    return "\n".join(out)


def sig_html(sig, name=None):
    s = esc(sig)
    s = s.replace("-&gt;", '<span class="kw">-&gt;</span>')
    if name:
        target = esc(name)
        s = s.replace(target, f'<span class="fn">{target}</span>', 1)
    s = re.sub(r"^(pub(?:\([a-z]+\))?\s+(?:fn|let|struct|enum|suberror|impl))\b",
               r'<span class="kw">\1</span>', s)
    return s


def variant_name(member):
    m = re.match(r"([A-Za-z0-9_]+)", member)
    return m.group(1) if m else member


def members_html(t, pkg, field_mode=False):
    if not t["members"]:
        return ""
    rows = []
    for member in t["members"]:
        if field_mode:
            fname, ftype = member
            sig = f"{fname} : {ftype}"
            doc = pkg["fields"].get((t["name"], fname), "")
        else:
            sig = member
            doc = pkg["variants"].get((t["name"], variant_name(member)), "")
        row = f'<div class="api-var"><div class="api-sig api-sig--variant">{esc(sig)}</div>'
        if doc:
            row += f'<div class="api-vdoc">{render_doc(doc)}</div>'
        row += "</div>"
        rows.append(row)
    return '<div class="api-sub">' + "\n".join(rows) + "</div>"


def type_item(t, pkg):
    anchors = []
    kind_label = {"struct": "struct", "enum": "enum", "suberror": "suberror", "trait": "trait"}[t["kind"]]
    pub = "pub(all) " if t.get("all") else ("pub(open) " if t["kind"] == "trait" else "pub ")
    sig = f"{pub}{kind_label} {t['name']}"
    doc = pkg["docs"].get(t["name"], "")
    out = []
    out.append(f'<section class="api-item" id="type-{t["name"]}">')
    out.append(f'<div class="api-sig">{sig_html(sig, t["name"])}</div>')
    if doc:
        out.append(f'<div class="api-desc">{render_doc(doc)}</div>')
    if t["kind"] == "struct":
        out.append(members_html(t, pkg, field_mode=True))
    elif t["kind"] in ("enum", "suberror"):
        out.append(members_html(t, pkg, field_mode=False))
    if t["impls"]:
        impls = "".join(f"<p><code>{esc(line)}</code></p>" for line in t["impls"])
        out.append(f'<div class="api-desc">{impls}</div>')
    out.append("</section>")
    anchors.append(("type", t["name"], f'#{t["name"]}'))
    for m in t["methods"]:
        mid = f"method-{t['name']}-{m['name']}"
        mdoc = pkg["docs"].get(f"{t['name']}::{m['name']}", "")
        out.append(f'<section class="api-item" id="{mid}">')
        out.append(f'<div class="api-sig">{sig_html(m["sig"], m["name"])}</div>')
        if mdoc:
            out.append(f'<div class="api-desc">{render_doc(mdoc)}</div>')
        out.append("</section>")
        anchors.append(("method", f"{t['name']}.{m['name']}", f"#method-{t['name']}-{m['name']}"))
    return "\n".join(out), anchors


def value_item(v, pkg, prefix=""):
    anchor = f"{prefix}fn-{v['name']}"
    doc = pkg["docs"].get(v["name"], "")
    out = [
        f'<section class="api-item" id="{anchor}">',
        f'<div class="api-sig">{sig_html(v["sig"], v["name"])}</div>',
    ]
    if doc:
        out.append(f'<div class="api-desc">{render_doc(doc)}</div>')
    out.append("</section>")
    return "\n".join(out), (v["name"], f"#{anchor}")


def build():
    packages = parse_all()
    toc_parts = []
    body_parts = []
    rendered = {}
    for pkg_idx, pkg in enumerate(packages):
        rendered[pkg["name"]] = {"values": [], "types": [], "methods": []}
        pkg_anchor = "pkg-root" if pkg_idx == 0 else "pkg-laws"
        toc_parts.append(f'<a class="toc-h" href="#{pkg_anchor}">{esc(pkg["name"])}</a>')
        body_parts.append(f'<section class="api-group" id="{pkg_anchor}">')
        body_parts.append(f'<h2>{esc(pkg["name"])}</h2>')
        body_parts.append(f'<p class="api-group-sub">Public interface generated from pkg.generated.mbti and source /// comments.</p>')
        if pkg["values"]:
            body_parts.append('<h3 class="api-subhead" id="' + ("values-root" if pkg_idx == 0 else "values-laws") + '">Values</h3>')
            for v in pkg["values"]:
                html_item, (label, anchor) = value_item(v, pkg)
                body_parts.append(html_item)
                # prefix laws values with pkg label in TOC
                disp = label if pkg_idx == 0 else f"laws.{label}"
                toc_parts.append(f'<a href="{anchor}">{esc(disp)}</a>')
                rendered[pkg["name"]]["values"].append(label)
        if pkg["types"]:
            body_parts.append('<h3 class="api-subhead" id="' + ("types-root" if pkg_idx == 0 else "types-laws") + '">Types</h3>')
            for t in pkg["types"]:
                if t["kind"] == "suberror":
                    continue
                html_item, anchors = type_item(t, pkg)
                body_parts.append(html_item)
                rendered[pkg["name"]]["types"].append(t["name"])
                toc_parts.append(f'<a href="#type-{t["name"]}">{esc(t["name"])}</a>')
                for m in t["methods"]:
                    rendered[pkg["name"]]["methods"].append(f"{t['name']}::{m['name']}")
                for kind, label, href in anchors:
                    if kind == "method":
                        toc_parts.append(f'<a class="toc-sub" href="{href}">{esc(label)}</a>')
            errors = [t for t in pkg["types"] if t["kind"] == "suberror"]
            if errors:
                body_parts.append('<h3 class="api-subhead" id="errors-root">Errors</h3>')
                for t in errors:
                    html_item, anchors = type_item(t, pkg)
                    body_parts.append(html_item)
                    rendered[pkg["name"]]["types"].append(t["name"])
                    toc_parts.append(f'<a href="#type-{t["name"]}">{esc(t["name"])}</a>')
                    for kind, label, href in anchors:
                        if kind == "method":
                            toc_parts.append(f'<a class="toc-sub" href="{href}">{esc(label)}</a>')
        body_parts.append("</section>")
    # coverage check: every declared value, type, method is rendered
    for pkg in packages:
        names = set(rendered[pkg["name"]]["values"])
        for t in pkg["types"]:
            names.add(t["name"])
            for m in t["methods"]:
                names.add(f"{t['name']}::{m['name']}")
        expected = set()
        for v in pkg["values"]:
            expected.add(v["name"])
        for t in pkg["types"]:
            expected.add(t["name"])
            for m in t["methods"]:
                expected.add(f"{t['name']}::{m['name']}")
        missing = expected - names
        if missing:
            raise SystemExit(f"{pkg['name']}: missing from API page: {', '.join(sorted(missing))}")
    toc_html = "\n".join(toc_parts)
    content_html = "\n".join(body_parts)
    page = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>API reference — moonsft</title>
<meta name="description" content="Complete public API reference for moonsft: every value, type, method and error generated from pkg.generated.mbti and source documentation comments.">
<link rel="icon" href="{FAVICON}">
{BOOT}
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=DM+Mono:ital,wght@0,300;0,400;0,500&family=Instrument+Serif:ital@0;1&family=Manrope:wght@300;400;500;600;700&display=swap" rel="stylesheet">
<link rel="stylesheet" href="assets/css/site.css">
</head>
<body>
{HEADER}
<main>
<section class="page-intro wrap">
  <span class="eyebrow" data-zh="API 参考 · 从接口文件与源码注释生成">API reference · generated from the interface and source comments</span>
  <h1 data-zh-html="完整的<em class=&quot;grad-text&quot;>公开表面。</em>">The whole <em class="grad-text">public surface.</em></h1>
  <p class="lead" data-zh="按包列出每一个公开值、类型、方法、字段、枚举变体与错误，顺序便于查找；本页由 scripts/gen_api.py 从各包的接口文件与源码文档注释自动生成，CI 重跑后要求零差异。">Every public value, type, method, field, variant and error grouped by package and ordered for lookup. This page is generated by scripts/gen_api.py from each package's interface file and source documentation comments; CI re-runs it and requires no diff.</p>
</section>
<div class="wrap docs-layout">
  <aside class="toc" data-spy aria-label="API contents">
    <div class="toc-title" data-zh="目录">Contents</div>
    {toc_html}
  </aside>
  <div class="content-col">
    {content_html}
  </div>
</div>
</main>
{FOOTER}
<script src="assets/js/site.js" defer></script>
</body>
</html>
"""
    OUT.write_text(page, encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}")


if __name__ == "__main__":
    build()
