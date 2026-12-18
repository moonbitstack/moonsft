#!/usr/bin/env python3
"""Build the moonsft logo lab: candidate SVGs plus the preview board.

Every candidate is a single 64x64 vector mark made only of smooth paths (no
boxed container, no <rect>), shipped in a prism-colour build and a monochrome
build driven by currentColor.
"""
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent
SVG_DIR = ROOT / "svg"

PRISM = [
    ("0", "#2ec5f4"),
    (".38", "#8b7bf7"),
    (".7", "#ff8fb7"),
    ("1", "#ffb18c"),
]


def stops(indent="      "):
    return "\n".join(
        f'{indent}<stop offset="{o}" stop-color="{c}"/>' for o, c in PRISM
    )


def grad(gid, x1, y1, x2, y2):
    return (
        f'    <linearGradient id="{gid}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" '
        f'gradientUnits="userSpaceOnUse">\n{stops()}\n    </linearGradient>'
    )


# --------------------------------------------------------------------------
# A. Prism Strata - an isometric resin slab cut into three strata.
# --------------------------------------------------------------------------
def strata_color(u):
    g, glass = f"{u}-prism", f"{u}-glass"
    return f"""<defs>
{grad(g, 8, 53, 57, 11)}
    <linearGradient id="{glass}" x1="14" y1="13" x2="46" y2="34" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#ffffff" stop-opacity=".48"/>
      <stop offset=".55" stop-color="#ffffff" stop-opacity=".12"/>
      <stop offset="1" stop-color="#ffffff" stop-opacity=".04"/>
    </linearGradient>
  </defs>
  <path d="M8 22.5 32 10.5 56 22.5v6.4L32 40.9 8 28.9Z" fill="url(#{g})" fill-opacity=".84"/>
  <path d="M8 30.3 32 42.3 56 30.3v4.4L32 46.7 8 34.7Z" fill="url(#{g})" fill-opacity=".88"/>
  <path d="M8 36.1 32 48.1 56 36.1v4.4L32 52.5 8 40.5Z" fill="url(#{g})"/>
  <path d="M32 10.5 56 22.5 32 34.5 8 22.5Z" fill="url(#{glass})"/>
  <ellipse cx="21.6" cy="19.4" rx="6.2" ry="1.35" transform="rotate(-26.57 21.6 19.4)" fill="#ffffff" fill-opacity=".6"/>
  <circle cx="45.6" cy="21.3" r="1.5" fill="#ffffff" fill-opacity=".82"/>"""


def strata_mono(u):
    return """  <path d="M8 22.5 32 10.5 56 22.5v6.4L32 40.9 8 28.9Z" fill="currentColor" fill-opacity=".34"/>
  <path d="M8 30.3 32 42.3 56 30.3v4.4L32 46.7 8 34.7Z" fill="currentColor" fill-opacity=".66"/>
  <path d="M8 36.1 32 48.1 56 36.1v4.4L32 52.5 8 40.5Z" fill="currentColor"/>
  <path d="M32 10.5 56 22.5 32 34.5 8 22.5Z" fill="#ffffff" fill-opacity=".16"/>
  <ellipse cx="21.6" cy="19.4" rx="6.2" ry="1.35" transform="rotate(-26.57 21.6 19.4)" fill="#ffffff" fill-opacity=".46"/>
  <circle cx="45.6" cy="21.3" r="1.5" fill="#ffffff" fill-opacity=".6"/>"""


# --------------------------------------------------------------------------
# B. Refracted S - a geometric S with chromatic dispersion fringes.
# --------------------------------------------------------------------------
S_MAIN = "M46.5 14h-20a9 9 0 0 0 0 18h10a9 9 0 0 1 0 18h-20"
S_LOW = "M44.3 15.06h-20a9 9 0 0 0 0 18h10a9 9 0 0 1 0 18h-20"
S_HIGH = "M48.7 12.94h-20a9 9 0 0 0 0 18h10a9 9 0 0 1 0 18h-20"


def s_color(u):
    g = f"{u}-prism"
    return f"""<defs>
{grad(g, 15, 54, 50, 12)}
  </defs>
  <g fill="none" stroke-linecap="round" stroke-linejoin="round" stroke-width="8.2">
    <path d="{S_LOW}" stroke="#2ec5f4" stroke-opacity=".58"/>
    <path d="{S_HIGH}" stroke="#ffb18c" stroke-opacity=".6"/>
    <path d="{S_MAIN}" stroke="url(#{g})"/>
  </g>"""


def s_mono(u):
    return f"""  <g fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="8.2">
    <path d="{S_LOW}" stroke-opacity=".22"/>
    <path d="{S_HIGH}" stroke-opacity=".22"/>
    <path d="{S_MAIN}"/>
  </g>"""


# --------------------------------------------------------------------------
# C. Byte Core Ring - segmented ferrite torus, one spectral arc per shard.
# --------------------------------------------------------------------------
RING = [
    ("M30.52 48.94A17 17 0 0 1 15.06 33.48", "#2ec5f4"),
    ("M15.06 30.52A17 17 0 0 1 30.52 15.06", "#8b7bf7"),
    ("M33.48 15.06A17 17 0 0 1 48.94 30.52", "#ff8fb7"),
    ("M48.94 33.48A17 17 0 0 1 33.48 48.94", "#ffb18c"),
]
RING_GLINT = "M20.58 26.68A12.6 12.6 0 0 1 27.28 20.32"


def ring_color(u):
    arcs = "\n".join(f'    <path d="{d}" stroke="{c}"/>' for d, c in RING)
    return f"""  <g transform="rotate(18 32 32)">
    <g fill="none" stroke-width="9.6">
{arcs}
    </g>
    <path d="{RING_GLINT}" fill="none" stroke="#ffffff" stroke-width="1.5" stroke-linecap="round" stroke-opacity=".72"/>
  </g>"""


def ring_mono(u):
    arcs = "\n".join(f'    <path d="{d}"/>' for d, _ in RING)
    return f"""  <g transform="rotate(18 32 32)">
    <g fill="none" stroke="currentColor" stroke-width="9.6">
{arcs}
    </g>
    <path d="{RING_GLINT}" fill="none" stroke="#ffffff" stroke-width="1.5" stroke-linecap="round" stroke-opacity=".45"/>
  </g>"""


# --------------------------------------------------------------------------
# D. Moon Slice - a crescent cut off a disc, the slice itself as the mark.
# --------------------------------------------------------------------------
CRESCENT = (
    "M52.22 42.03A21.5 21.5 0 1 1 37.68 10.97"
    "A21.5 21.5 0 0 0 52.22 42.03Z"
)
MOON_GLINT = "M19.17 40.1A16.2 16.2 0 0 1 17.98 26.46"


def moon_color(u):
    g = f"{u}-prism"
    return f"""<defs>
{grad(g, 12, 53, 52, 12)}
  </defs>
  <path d="{CRESCENT}" fill="url(#{g})"/>
  <path d="{MOON_GLINT}" fill="none" stroke="#ffffff" stroke-width="1.8" stroke-linecap="round" stroke-opacity=".52"/>
  <circle cx="26.2" cy="46.6" r="1.4" fill="#ffffff" fill-opacity=".66"/>"""


def moon_mono(u):
    return f"""  <path d="{CRESCENT}" fill="currentColor"/>
  <path d="{MOON_GLINT}" fill="none" stroke="#ffffff" stroke-width="1.8" stroke-linecap="round" stroke-opacity=".38"/>
  <circle cx="26.2" cy="46.6" r="1.4" fill="#ffffff" fill-opacity=".48"/>"""


# --------------------------------------------------------------------------
# E. Split Beam - one cyan beam forks into violet, rose and peach shards.
# Chosen as the primary mark; final geometry: 45-degree axis shared by the
# stem and the violet ray, 34-degree fan steps, 6.4 stroke, 3.2 hub.
# --------------------------------------------------------------------------
BEAM_STEM = "M9.7 51.4 22.5 38.6"
BEAM_RAYS = [
    ("M22.5 38.6 47.6 13.5", "#8b7bf7"),
    ("M22.5 38.6 54.4 32.4", "#ff8fb7"),
    ("M22.5 38.6 50.6 50.5", "#ffb18c"),
]


def beam_color(u):
    rays = "\n".join(f'  <path d="{d}" stroke="{c}"/>' for d, c in BEAM_RAYS)
    return f"""<g fill="none" stroke-linecap="round" stroke-width="6.4">
{rays}
  <path d="{BEAM_STEM}" stroke="#2ec5f4"/>
</g>
<circle cx="22.5" cy="38.6" r="3.2" fill="#2ec5f4"/>"""


def beam_mono(u):
    rays = "\n".join(f'  <path d="{d}"/>' for d, _ in BEAM_RAYS)
    return f"""<g fill="none" stroke="currentColor" stroke-linecap="round" stroke-width="6.4">
{rays}
  <path d="{BEAM_STEM}"/>
</g>
<circle cx="22.5" cy="38.6" r="3.2" fill="currentColor"/>"""


# --------------------------------------------------------------------------
# Candidate registry
# --------------------------------------------------------------------------
CANDS = [
    {
        "id": "a",
        "slug": "a-strata",
        "zh": "棱镜层叠体",
        "en": "Prism Strata",
        "kind": "对象向 · 容器本体",
        "line": "把容器浇成一块等轴测树脂，再横切成三层透光切片。",
        "color": strata_color,
        "mono": strata_mono,
        "points": [
            ("容器三层", "顶面与两条侧带对应 8 B 头长、JSON 头部、连续张量字节；层间透明缝隙就是 8 字节对齐的接缝。"),
            ("主页同构", "直接沿用 Hero 的四片树脂切片、棱镜渐变与玻璃高光，放进导航栏像 Hero 的缩放徽记。"),
            ("立面明暗", "顶面浅玻璃、侧面实色，是五个方案里唯一有体积感的标记。"),
        ],
        "risk": "层次最多。16px favicon 下三条带会并成一块六边形色块，轮廓仍在，但层间语义丢失。",
    },
    {
        "id": "b",
        "slug": "b-refracted-s",
        "zh": "折射 S",
        "en": "Refracted S",
        "kind": "字母标 · Safetensors 的 S",
        "line": "一个几何 S，让棱镜色散把它错开成青、紫、玫、桃四道色边。",
        "color": s_color,
        "mono": s_mono,
        "points": [
            ("零拷贝切片", "主笔画是原始缓冲区，前后两道偏移色边是同一形状的视图：错位，而不重画。"),
            ("棱镜视角", "青与桃两道色边一冷一暖，顺序正是站点四段渐变从青到桃的走向。"),
            ("最好落地", "单笔画、粗字重，任何尺寸、单色印刷与头像裁切都稳定，后续做周边也最省事。"),
        ],
        "risk": "语义上偏品牌字母，不如 A、C、E 那样直接画出容器与分片；与已有 S 字标放在一起，辨识度靠色散维持。",
    },
    {
        "id": "c",
        "slug": "c-core-ring",
        "zh": "零拷贝磁环",
        "en": "Byte Core Ring",
        "kind": "对象向 · 磁芯与零拷贝",
        "line": "四段光谱磁环围出一个 0，光从环孔穿过，不在环上留下拷贝。",
        "color": ring_color,
        "mono": ring_mono,
        "points": [
            ("零拷贝", "环心是空的，读作 0：张量数据不落副本，只留指向原缓冲区的 BytesView 窗口。"),
            ("磁芯阵列", "呼应主页 03 节的光谱磁芯阵列与每个字节点亮的磁环；四段弧对应四片切片，斜向留缝避开十字轴。"),
            ("四段光谱", "青、紫、玫、桃沿环序排布，绕一圈正好走完一次折射。"),
        ],
        "risk": "分段圆环在 16px 下接近加载指示器或通用的光环标记，需要靠四角留缝与中性背景区分。",
    },
    {
        "id": "d",
        "slug": "d-moon-slice",
        "zh": "月牙切片",
        "en": "Moon Slice",
        "kind": "名称向 · moon + 切片",
        "line": "从圆盘上切下一弯月牙：它是被切出的切片，也是月的本体。",
        "color": moon_color,
        "mono": moon_mono,
        "points": [
            ("切片语义", "月牙不是另画的形状，而是圆盘减去偏移圆后剩下的那一份，正像 BytesView 只是原缓冲区的一段。"),
            ("名字直觉", "月牙直接对应 moonsft 的 moon；内弧高光与一点亮斑让被切走的部分看起来仍连着光。"),
            ("小尺寸最稳", "单一实心轮廓，16px favicon 与圆角应用图标里最不容易糊，也是五个里最容易被记住的外形。"),
        ],
        "risk": "月亮母题在开源项目里并不稀缺，与 Safetensors 容器的关联最弱；需要靠字标旁 “Safetensors · MoonBit” 副标补齐语境。",
    },
    {
        "id": "e",
        "slug": "e-split-beam",
        "zh": "分束棱镜",
        "en": "Split Beam",
        "kind": "已选定 · 功能向 · 分片路由",
        "line": "一束青光在索引点分开，射向紫、玫、桃三片分片。",
        "color": beam_color,
        "mono": beam_mono,
        "points": [
            ("分片路由", "一进三出就是 ShardIndex::parse 与 shard_of：一份 weight_map 把模型权重摊到多个分片文件。"),
            ("等角扇面", "主轴与入射束共线成 45°，另两束各偏 34°，加粗到 6.4 后三束在 16px 下仍各自分开；对应 15 种 dtype 共享同一套位宽表。"),
            ("最抽象", "没有容器外框，像站点里的光线轨迹，放在工程图与代码块旁不抢版面。"),
        ],
        "risk": "造型偏轻，35px 以下三条射线间距压缩，单独使用像通用分支图标；也不如 A、C 那样有明确的容器感。",
    },
]

COMPARE = [
    ("A", "棱镜层叠体", "容器三层 · 树脂切片", 4, 3, 4, 5, "低到中：小尺寸层间缝隙合并，轮廓仍清楚"),
    ("B", "折射 S", "Safetensors 字母 · 色散", 5, 5, 5, 4, "中：字母标强于容器意象"),
    ("C", "零拷贝磁环", "0 拷贝 · 磁芯阵列 · 四段弧", 4, 3, 4, 4, "中：分段环近似加载环或通用光环"),
    ("D", "月牙切片", "moon · 切片 · 单一轮廓", 5, 5, 5, 3, "中：月亮母题常见，容器关联最弱"),
    ("E", "分束棱镜", "分片路由 · 光谱分束", 3, 2, 4, 4, "偏高：小尺寸与通用分支图标混淆"),
]

PICK = [
    ("要主页延续性最强", "A 棱镜层叠体", "和 Hero 的树脂切片、棱镜渐变、玻璃高光是同一套语言，导航栏里不用改任何配色变量。"),
    ("要一枚经典、耐用的字母标", "B 折射 S", "单笔画几何 S 加两道色散，缩到 16px 与单色印刷都稳，适合做 GitHub 头像与周边印章。"),
    ("要强调零拷贝与磁芯阵列", "C 零拷贝磁环", "空心的 0 与主页 03 节磁环阵列互为注脚，四段弧天然讲完切片与光谱。"),
    ("要最快被记住", "D 月牙切片", "外形最简单、最像独立应用图标，名字里的 moon 一眼可读。"),
    ("要强调分片路由与光谱", "E 分束棱镜", "一进三出直接画出 shard_of 的路由与 dtype 光谱，适合作为偏工程、最轻的一枚。"),
]

CHECKLIST = [
    ("docs/assets/logo.svg", "换成选定的彩色版本；同时保留同目录的 <code>-mono.svg</code> 或在页面内联单色版。"),
    ("docs/{index,guide,api,showcase}.html", "同步导航内联 SVG、页脚 <code>currentColor</code> 单色版，以及四个页面的 <code>&lt;link rel=\"icon\"&gt;</code> data-URI（16px 精简路径）。"),
    ("README.md", "顶部 84×84 的 <code>docs/assets/logo.svg</code> 随文件替换自动生效，无需改结构。"),
    ("scripts/check_site.py", "五个候选都满足现行规则（无 <code>&lt;rect&gt;</code>、至少两条 <code>&lt;path&gt;</code>）；若最终版本调整了结构，同步放宽或改写 logo 检查。"),
    ("复核与提交", "本地跑 <code>python scripts/check_site.py</code>，再用无头浏览器截亮/暗两套主题核对，最后按仓库规矩提交（<code>git commit -s</code>，不写任何工具或模型署名）。"),
]

_counter = [0]


def mark(c, size, mono=False):
    _counter[0] += 1
    uid = f"{c['id']}{_counter[0]}"
    inner = c["mono"](uid) if mono else c["color"](uid)
    return (
        f'<svg class="mk" viewBox="0 0 64 64" width="{size}" height="{size}" '
        f'fill="none" aria-hidden="true">{inner}</svg>'
    )


def svg_file(candidate, uid, mono=False):
    inner = candidate["mono"](uid) if mono else candidate["color"](uid)
    body = "\n".join("  " + line if line.strip() else line for line in inner.splitlines())
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" fill="none">\n'
        f"{body}\n</svg>\n"
    )


def write_svgs():
    SVG_DIR.mkdir(parents=True, exist_ok=True)
    for c in CANDS:
        (SVG_DIR / f"{c['slug']}.svg").write_text(
            svg_file(c, c["slug"]), encoding="utf-8"
        )
        (SVG_DIR / f"{c['slug']}-mono.svg").write_text(
            svg_file(c, c["slug"], mono=True), encoding="utf-8"
        )


CSS = r"""
*{box-sizing:border-box}
:root{
  --bg:#08111a; --bg-2:#0c1925; --ink:#eef4f8; --ink-2:#a9bcc9; --ink-3:#748a9a;
  --line:rgba(180,215,235,.14); --line-2:rgba(180,215,235,.28);
  --glass:rgba(17,33,47,.62); --glass-2:rgba(21,41,59,.8);
  --cyan:#55dcff; --violet:#aea1ff; --rose:#ffa5c9; --peach:#ffc5a8;
  --tile-d:#08111a; --tile-l:#edf3f6;
  --serif:"Instrument Serif","Iowan Old Style",Georgia,"Songti SC","STSong",serif;
  --sans:"Manrope",system-ui,-apple-system,"PingFang SC","Microsoft YaHei",sans-serif;
  --mono:"DM Mono",ui-monospace,SFMono-Regular,Consolas,"Microsoft YaHei",monospace;
  color-scheme:dark;
}
html[data-theme="light"]{
  --bg:#edf3f6; --bg-2:#f7fafb; --ink:#12202b; --ink-2:#506574; --ink-3:#7d92a0;
  --line:rgba(18,32,43,.12); --line-2:rgba(18,32,43,.26);
  --glass:rgba(255,255,255,.56); --glass-2:rgba(255,255,255,.82);
  --cyan:#0f9fd0; --violet:#6a57e8; --rose:#e25c8c; --peach:#d97a4f;
  color-scheme:light;
}
html{scroll-behavior:smooth}
body{
  margin:0;background:var(--bg);color:var(--ink);font-family:var(--sans);
  font-size:15px;line-height:1.65;-webkit-font-smoothing:antialiased;
  background-image:
    radial-gradient(ellipse 46% 30% at 82% 2%, rgba(139,123,247,.2), transparent 68%),
    radial-gradient(ellipse 40% 26% at 96% 30%, rgba(255,143,183,.12), transparent 66%),
    radial-gradient(ellipse 48% 32% at 4% 38%, rgba(46,197,244,.11), transparent 68%),
    radial-gradient(ellipse 44% 30% at 48% 100%, rgba(255,177,140,.1), transparent 70%);
  background-attachment:fixed;
  transition:background-color .25s ease,color .25s ease;
}
html[data-theme="light"] body{
  background-image:
    radial-gradient(ellipse 46% 30% at 82% 2%, rgba(139,123,247,.14), transparent 68%),
    radial-gradient(40% 26% at 96% 30%, rgba(255,143,183,.14), transparent 66%),
    radial-gradient(ellipse 48% 32% at 4% 38%, rgba(46,197,244,.14), transparent 68%),
    radial-gradient(ellipse 44% 30% at 48% 100%, rgba(255,177,140,.16), transparent 70%);
}
.lab-wrap{max-width:1180px;margin:0 auto;padding:0 36px}
.mono{font-family:var(--mono)}

/* top bar */
.lab-top{position:sticky;top:0;z-index:20;background:color-mix(in srgb,var(--bg) 82%,transparent);-webkit-backdrop-filter:blur(14px) saturate(1.15);backdrop-filter:blur(14px) saturate(1.15);border-bottom:1px solid var(--line)}
.top-row{display:flex;align-items:center;justify-content:space-between;gap:18px;padding-top:14px;padding-bottom:14px}
.lab-brand{display:flex;align-items:center;gap:9px;font-family:var(--serif);font-size:22px;line-height:1}
.lab-dot{width:9px;height:9px;border-radius:50%;background:linear-gradient(135deg,#2ec5f4,#8b7bf7 38%,#ff8fb7 70%,#ffb18c);box-shadow:0 0 10px rgba(139,123,247,.6)}
.lab-sep{color:var(--ink-3);font-family:var(--mono);font-size:14px}
.lab-brand .mono{font-family:var(--mono);font-size:11px;letter-spacing:.14em;text-transform:uppercase;color:var(--ink-2);margin-left:2px}
.top-right{display:flex;align-items:center;gap:16px;min-width:0}
.top-note{font-size:10px;letter-spacing:.06em;color:var(--ink-3);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.theme-switch{display:inline-flex;border:1px solid var(--line-2);border-radius:999px;padding:2px;background:var(--glass);flex-shrink:0}
.theme-switch button{appearance:none;border:0;background:none;color:var(--ink-2);font-family:var(--mono);font-size:10px;letter-spacing:.06em;padding:5px 12px;border-radius:999px;cursor:pointer;transition:background .2s,color .2s}
.theme-switch button.on{background:var(--ink);color:var(--bg)}

/* intro */
.intro{padding:72px 0 10px}
.kicker{font-size:10px;letter-spacing:.2em;text-transform:uppercase;color:var(--ink-3);margin:0 0 20px}
.kicker b{color:var(--ink-2);font-weight:500}
.intro h1{font-family:var(--serif);font-weight:400;font-size:clamp(40px,6.2vw,74px);line-height:1.02;letter-spacing:-.015em;margin:0 0 22px}
.intro h1 em{font-style:italic;background:linear-gradient(100deg,#2ec5f4,#8b7bf7 38%,#ff8fb7 70%,#ffb18c);-webkit-background-clip:text;background-clip:text;color:transparent;padding-right:.08em}
.intro-lead{max-width:760px;font-size:16.5px;line-height:1.78;color:var(--ink-2);margin:0 0 34px}
.intro-lead b{color:var(--ink);font-weight:600}
.brief{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}
.brief article{border:1px solid var(--line);border-radius:16px;padding:18px 20px 17px;background:var(--glass);box-shadow:inset 0 1px 0 rgba(255,255,255,.06)}
.brief h3{margin:0 0 8px;font-size:11px;letter-spacing:.12em;text-transform:uppercase;font-family:var(--mono);font-weight:500;color:var(--ink-2)}
.brief p{margin:0;font-size:13.5px;line-height:1.72;color:var(--ink-2)}
.brief code,.notes code,.pick code,.checklist code{font-family:var(--mono);font-size:.88em;background:color-mix(in srgb,var(--ink) 8%,transparent);padding:1px 5px;border-radius:4px}

/* current strip */
.current{display:flex;gap:20px;align-items:center;margin-top:22px;border:1px dashed var(--line-2);border-radius:16px;padding:16px 20px}
.current .old{flex-shrink:0;width:66px;height:66px;border-radius:14px;background:var(--tile-d);display:grid;place-items:center}
.current .old img{width:46px;height:46px;display:block;filter:brightness(1.12)}
.current .tag{font-family:var(--mono);font-size:10px;letter-spacing:.14em;text-transform:uppercase;color:var(--ink-3);margin:0 0 3px}
.current p{margin:0;font-size:14px;line-height:1.7;color:var(--ink-2)}
.current b{color:var(--ink);font-weight:600}

/* candidates */
.cand{margin-top:54px;border:1px solid var(--line);border-radius:22px;background:var(--glass);box-shadow:0 24px 60px -40px rgba(0,0,0,.55),inset 0 1px 0 rgba(255,255,255,.07);overflow:hidden}
.cand-head{display:flex;align-items:center;gap:18px;padding:22px 26px 20px;border-bottom:1px solid var(--line);flex-wrap:wrap}
.cand-letter{width:46px;height:46px;border-radius:13px;display:grid;place-items:center;font-family:var(--serif);font-style:italic;font-size:28px;line-height:1;color:var(--ink);border:1px solid var(--line-2);background:color-mix(in srgb,var(--ink) 5%,transparent);flex-shrink:0}
.cand-title{display:flex;flex-direction:column;gap:3px}
.cand-title h2{margin:0;font-family:var(--serif);font-weight:400;font-size:30px;line-height:1.05;letter-spacing:-.01em;display:flex;align-items:baseline;gap:12px;flex-wrap:wrap}
.cand-title h2 span{font-family:var(--mono);font-size:11px;letter-spacing:.1em;text-transform:uppercase;color:var(--ink-3)}
.cand-head .kind{margin:0;font-size:10.5px;letter-spacing:.1em;color:var(--ink-2);font-family:var(--mono)}
.cand-head .line{margin:0 0 0 auto;max-width:430px;line-height:1.45;color:var(--ink-2);font-style:italic;font-family:var(--serif);font-size:17.5px}
.cand-body{display:grid;grid-template-columns:minmax(0,1fr) 330px;gap:26px;padding:24px 26px 28px}
.stage{display:flex;flex-direction:column;gap:10px;min-width:0}
.tiles{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.tile{height:196px;border-radius:16px;display:grid;place-items:center;position:relative;overflow:hidden;border:1px solid transparent}
.tile.dark,.ladder,.lk.dark,.tab.dark{background:var(--tile-d);border-color:rgba(180,215,235,.16);color:#eef4f8}
.tile.light,.lk.light,.tab.light{background:var(--tile-l);border-color:rgba(18,32,43,.1);color:#12202b}
.tile.dark{background-image:radial-gradient(ellipse 60% 55% at 72% 18%,rgba(139,123,247,.2),transparent 70%),radial-gradient(ellipse 60% 55% at 16% 86%,rgba(46,197,244,.14),transparent 70%)}
.tile.light{background-image:radial-gradient(ellipse 60% 55% at 72% 18%,rgba(139,123,247,.14),transparent 70%),radial-gradient(ellipse 60% 55% at 16% 86%,rgba(46,197,244,.16),transparent 70%)}
.tile .mk{display:block;filter:drop-shadow(0 10px 18px rgba(0,0,0,.22))}
.tile.light .mk{filter:drop-shadow(0 8px 14px rgba(58,96,128,.2))}

.ladder{display:flex;align-items:flex-end;gap:22px;padding:14px 20px 12px;border:1px solid rgba(180,215,235,.16);border-radius:14px;flex-wrap:wrap}
.ladder .cap{font-family:var(--mono);font-size:9px;letter-spacing:.14em;text-transform:uppercase;color:#748a9a;align-self:center;margin-right:4px}
.ladder figure{margin:0;display:flex;flex-direction:column;align-items:center;gap:7px}
.ladder figcaption{font-family:var(--mono);font-size:9px;letter-spacing:.06em;color:#748a9a}
.ladder .sep{width:1px;align-self:stretch;background:rgba(180,215,235,.14);margin:0 2px}

.lockups{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.lk{border-radius:14px;border:1px solid transparent;padding:13px 18px;display:flex;align-items:center;min-height:62px;gap:10px;overflow:hidden}
.lk.dark{border-color:rgba(180,215,235,.16)}
.lk.light{border-color:rgba(18,32,43,.1)}
.navlock{display:flex;align-items:center;gap:10px;min-width:0}
.navlock .word{font-family:var(--serif);font-size:27px;line-height:1;letter-spacing:-.01em}
.navlock .sub{font-family:var(--mono);font-size:7.5px;letter-spacing:.18em;text-transform:uppercase;color:#748a9a;margin-left:4px;padding-left:9px;border-left:1px solid rgba(180,215,235,.16);white-space:nowrap}
.lk.light .sub{color:#7d92a0;border-left-color:rgba(18,32,43,.12)}
.navlock .mk{flex-shrink:0;filter:drop-shadow(0 3px 6px rgba(80,120,160,.22))}
.footlock{display:flex;align-items:center;gap:10px}
.footlock .tagline{font-family:var(--serif);font-style:italic;font-size:19px;line-height:1.1;color:#a9bcc9}
.lk.light .footlock .tagline{color:#506574}

.tabs{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.tab{display:flex;align-items:center;gap:8px;border-radius:12px 12px 12px 12px;border:1px solid transparent;padding:6px 12px;min-width:0}
.tab.dark{border-color:rgba(180,215,235,.16)}
.tab.light{border-color:rgba(18,32,43,.1)}
.tab .mk{flex-shrink:0}
.tab span{font-family:var(--sans);font-size:11px;line-height:1.2;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;opacity:.82}
.tab i{font-style:normal;margin-left:auto;font-size:11px;opacity:.4}

.notes{min-width:0;display:flex;flex-direction:column;gap:16px;border-left:1px solid var(--line);padding-left:24px}
.notes .ncap{margin:0;font-family:var(--mono);font-size:9.5px;letter-spacing:.14em;text-transform:uppercase;color:var(--ink-3);font-weight:500}
.notes .map{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:12px}
.notes .map li{display:grid;grid-template-columns:72px 1fr;gap:10px;align-items:baseline;padding-top:11px;border-top:1px solid var(--line)}
.notes .map b{font-size:12px;letter-spacing:.04em;color:var(--ink);font-weight:600;line-height:1.5}
.notes .map span{font-size:13px;line-height:1.68;color:var(--ink-2)}
.notes .risk{margin:0;padding:12px 14px;border-radius:12px;border:1px solid var(--line);background:color-mix(in srgb,var(--ink) 4%,transparent);font-size:12.5px;line-height:1.65;color:var(--ink-2)}
.notes .risk span{display:block;font-family:var(--mono);font-size:9.5px;letter-spacing:.14em;text-transform:uppercase;color:var(--ink-3);margin-bottom:4px}

/* sections */
.sec{margin-top:70px}
.sec-rule{display:flex;align-items:baseline;gap:14px;border-bottom:1px solid var(--line);padding-bottom:10px;margin-bottom:22px}
.sec-rule b{font-family:var(--mono);font-size:10.5px;letter-spacing:.14em;text-transform:uppercase;font-weight:500;color:var(--ink)}
.sec-rule span{font-family:var(--mono);font-size:10.5px;letter-spacing:.06em;color:var(--ink-3)}
.sec h2{font-family:var(--serif);font-weight:400;font-size:clamp(28px,3.6vw,42px);line-height:1.06;letter-spacing:-.01em;margin:0 0 18px}
.sec h2 em{font-style:italic;color:var(--ink-2)}

.table-wrap{overflow-x:auto;border:1px solid var(--line);border-radius:16px;background:var(--glass)}
table{border-collapse:collapse;width:100%;min-width:860px;font-size:12.5px}
th{font-family:var(--mono);font-size:9.5px;letter-spacing:.12em;text-transform:uppercase;color:var(--ink-3);font-weight:500;text-align:left;padding:12px 14px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:13px 14px;border-bottom:1px solid var(--line);vertical-align:top;color:var(--ink-2);line-height:1.55}
tr:last-child td{border-bottom:none}
td b{color:var(--ink);font-weight:600}
td .who{display:flex;align-items:baseline;gap:8px;white-space:nowrap}
td .who i{font-family:var(--serif);font-style:italic;font-size:16px;color:var(--ink-3);width:14px}
.dots{font-family:var(--mono);font-size:10.5px;letter-spacing:.1em;color:var(--ink);white-space:nowrap}
td.risk-col{min-width:220px}

.pick{display:grid;grid-template-columns:repeat(5,1fr);gap:10px}
.pick article{border:1px solid var(--line);border-radius:16px;padding:16px 16px 15px;background:var(--glass);display:flex;flex-direction:column;gap:8px}
.pick .want{font-family:var(--mono);font-size:9.5px;letter-spacing:.1em;text-transform:uppercase;color:var(--ink-3);line-height:1.5}
.pick .pickname{font-family:var(--serif);font-size:21px;line-height:1.15;display:flex;align-items:baseline;gap:7px}
.pick .pickname i{font-style:italic;font-size:15px;color:var(--ink-3)}
.pick p{margin:0;font-size:12.5px;line-height:1.65;color:var(--ink-2)}

.checklist{list-style:none;margin:0;padding:0;display:grid;grid-template-columns:1fr 1fr;gap:10px}
.checklist li{border:1px solid var(--line);border-radius:14px;padding:14px 16px;background:var(--glass);display:grid;grid-template-columns:26px 1fr;gap:4px 10px}
.checklist li:last-child{grid-column:1 / -1}
.checklist .idx{font-family:var(--mono);font-size:10px;color:var(--ink-3);padding-top:3px}
.checklist b{display:block;font-family:var(--mono);font-size:11.5px;font-weight:500;letter-spacing:.02em;color:var(--ink);margin-bottom:3px;word-break:break-word}
.checklist span{font-size:13px;line-height:1.68;color:var(--ink-2)}

footer{margin-top:76px;border-top:1px solid var(--line);padding:22px 0 40px}
.foot-row{display:flex;justify-content:space-between;gap:18px;flex-wrap:wrap;font-family:var(--mono);font-size:10px;letter-spacing:.08em;color:var(--ink-3)}
.foot-row b{color:var(--ink-2);font-weight:500}

@media (max-width:1040px){
  .cand-body{grid-template-columns:1fr}
  .notes{border-left:none;padding-left:0;border-top:1px solid var(--line);padding-top:18px}
  .cand-head .line{margin-left:0;max-width:none}
  .pick{grid-template-columns:repeat(2,1fr)}
  .pick article:last-child{grid-column:1 / -1}
  .brief{grid-template-columns:1fr}
  .top-note{display:none}
}
@media (max-width:700px){
  .lab-wrap{padding:0 18px}
  .cand-head{padding:18px 16px 16px}
  .cand-body{padding:16px}
  .ladder{gap:14px;padding:12px 14px}
  .checklist{grid-template-columns:1fr}
  .tiles{gap:8px}
  .tile{height:150px}
  .lockups,.tabs{grid-template-columns:1fr}
  .pick{grid-template-columns:1fr}
  .current{flex-direction:column;align-items:flex-start;gap:12px}
}
"""

JS = r"""
(function(){
  var bs=document.querySelectorAll('[data-theme-set]');
  var q=new URLSearchParams(location.search).get('theme');
  if(q==='light'||q==='dark'){
    document.documentElement.setAttribute('data-theme',q);
    bs.forEach(function(x){x.classList.toggle('on',x.getAttribute('data-theme-set')===q)});
  }
  bs.forEach(function(b){
    b.addEventListener('click',function(){
      var t=b.getAttribute('data-theme-set');
      document.documentElement.setAttribute('data-theme',t);
      bs.forEach(function(x){x.classList.toggle('on',x===b)});
    });
  });
})();
"""


def dots(n):
    return f'<span class="dots" aria-label="{n} / 5">{"●" * n}{"○" * (5 - n)}</span>'


def nav_lock(c):
    return (
        '<div class="navlock">'
        + mark(c, 35)
        + '<span class="word">moonsft</span>'
        + '<span class="sub">Safetensors · MoonBit</span>'
        + "</div>"
    )


def foot_lock(c):
    return (
        '<div class="footlock">'
        + mark(c, 26, mono=True)
        + '<span class="tagline">Cast once. Refract forever.</span>'
        + "</div>"
    )


def candidate_html(c):
    body = []
    body.append(f'<article class="cand" id="cand-{c["id"]}">')
    body.append(
        f'<div class="cand-head"><div class="cand-letter" aria-hidden="true">{c["id"]}</div>'
        f'<div class="cand-title"><h2>{c["zh"]} <span>{c["en"]}</span></h2>'
        f'<p class="kind">{c["kind"]}</p></div>'
        f'<p class="line">{c["line"]}</p></div>'
    )
    ladder = (
        '<div class="ladder">'
        '<span class="cap">尺寸阶梯</span>'
        + f'<figure>{mark(c, 64)}<figcaption>64 px</figcaption></figure>'
        + f'<figure>{mark(c, 40)}<figcaption>40 px</figcaption></figure>'
        + f'<figure>{mark(c, 35)}<figcaption>35 · 导航</figcaption></figure>'
        + f'<figure>{mark(c, 26)}<figcaption>26 · 页脚</figcaption></figure>'
        + f'<figure>{mark(c, 16)}<figcaption>16 · favicon</figcaption></figure>'
        + "</div>"
    )
    lockups = (
        '<div class="lockups">'
        f'<div class="lk dark">{nav_lock(c)}</div>'
        f'<div class="lk light">{nav_lock(c)}</div>'
        f'<div class="lk dark">{foot_lock(c)}</div>'
        f'<div class="lk light">{foot_lock(c)}</div>'
        "</div>"
    )
    tabs = (
        '<div class="tabs">'
        f'<div class="tab light">{mark(c, 16)}<span>moonsft — Zero-copy Safetensors codec</span><i>×</i></div>'
        f'<div class="tab dark">{mark(c, 16)}<span>moonsft — Zero-copy Safetensors codec</span><i>×</i></div>'
        "</div>"
    )
    stage = (
        '<div class="stage">'
        + '<div class="tiles">'
        + f'<div class="tile dark">{mark(c, 148)}</div>'
        + f'<div class="tile light">{mark(c, 148)}</div>'
        + "</div>"
        + ladder
        + lockups
        + tabs
        + "</div>"
    )
    items = "".join(
        f"<li><b>{term}</b><span>{text}</span></li>" for term, text in c["points"]
    )
    notes = (
        '<div class="notes">'
        + '<p class="ncap mono">语义拆解</p>'
        + f'<ul class="map">{items}</ul>'
        + f'<p class="risk"><span>短板</span>{c["risk"]}</p>'
        + "</div>"
    )
    body.append(f'<div class="cand-body">{stage}{notes}</div>')
    body.append("</article>")
    return "".join(body)


def page_html():
    rows = []
    for cid, name, sem, s35, s16, mono, home, risk in COMPARE:
        rows.append(
            "<tr>"
            f'<td><div class="who"><i>{cid}</i><b>{name}</b></div></td>'
            f"<td>{sem}</td>"
            f"<td>{dots(s35)}</td>"
            f"<td>{dots(s16)}</td>"
            f"<td>{dots(mono)}</td>"
            f"<td>{dots(home)}</td>"
            f'<td class="risk-col">{risk}</td>'
            "</tr>"
        )
    table = (
        '<div class="table-wrap"><table><thead><tr>'
        "<th>方案</th><th>核心语义</th><th>35 px</th><th>16 px</th>"
        "<th>单色</th><th>与主页同构</th><th>辨识风险</th>"
        "</tr></thead><tbody>" + "".join(rows) + "</tbody></table></div>"
    )
    picks = "".join(
        f'<article><span class="want">{want}</span>'
        f'<span class="pickname"><i>{sel.split(" ")[0]}</i>{sel.split(" ", 1)[1]}</span>'
        f"<p>{desc}</p></article>"
        for want, sel, desc in PICK
    )
    checks = "".join(
        f'<li><span class="idx">0{i + 1}</span><div><b>{title}</b><span>{desc}</span></div></li>'
        for i, (title, desc) in enumerate(CHECKLIST)
    )
    cands = "".join(candidate_html(c) for c in CANDS)
    return f"""<!DOCTYPE html>
<html lang="zh-CN" data-theme="dark">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>moonsft — Logo Lab · 五个替换方案</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Cdefs%3E%3ClinearGradient id='g' x1='8' y1='53' x2='57' y2='11' gradientUnits='userSpaceOnUse'%3E%3Cstop offset='0' stop-color='%232ec5f4'/%3E%3Cstop offset='.38' stop-color='%238b7bf7'/%3E%3Cstop offset='.7' stop-color='%23ff8fb7'/%3E%3Cstop offset='1' stop-color='%23ffb18c'/%3E%3C/linearGradient%3E%3C/defs%3E%3Cpath d='M8 22.5 32 10.5 56 22.5v6.4L32 40.9 8 28.9Z' fill='url(%23g)' fill-opacity='.84'/%3E%3Cpath d='M8 30.3 32 42.3 56 30.3v4.4L32 46.7 8 34.7Z' fill='url(%23g)' fill-opacity='.88'/%3E%3Cpath d='M8 36.1 32 48.1 56 36.1v4.4L32 52.5 8 40.5Z' fill='url(%23g)'/%3E%3C/svg%3E">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=DM+Mono:ital,wght@0,300;0,400;0,500&family=Instrument+Serif:ital@0;1&family=Manrope:wght@300;400;500;600;700&display=swap" rel="stylesheet">
<style>{CSS}</style>
</head>
<body>
<header class="lab-top">
  <div class="lab-wrap top-row">
    <div class="lab-brand"><span class="lab-dot" aria-hidden="true"></span><b>moonsft</b><span class="lab-sep">/</span><span class="mono">logo lab</span></div>
    <div class="top-right">
      <span class="top-note mono">5 个候选 · 64×64 单文件 SVG · 彩色 + 单色 · 无外框、无 &lt;rect&gt;</span>
      <div class="theme-switch" role="group" aria-label="预览主题">
        <button type="button" data-theme-set="dark" class="on">深色</button>
        <button type="button" data-theme-set="light">浅色</button>
      </div>
    </div>
  </div>
</header>
<main class="lab-wrap">
  <section class="intro">
    <p class="kicker mono"><b>Logo replacement</b> · 5 candidates · 2026-12-19 · 已选定 E</p>
    <h1>把容器、切片与棱镜<br><em>铸成一个符号。</em></h1>
    <p class="intro-lead">五个候选都从库本身长出来：一份 SafeTensors 容器的三段字节结构、零拷贝 <b>BytesView</b> 切片、<b>model.safetensors.index.json</b> 的分片路由，以及主页已经确立的浇铸树脂、棱镜色散与光谱磁芯三种视觉母题。每个方案都是一枚 64×64 的单文件矢量标记，同时提供棱镜彩色版与 <b>currentColor</b> 单色版。</p>
    <div class="brief">
      <article><h3>造型约束</h3><p>无外框、无底板、无 <code>&lt;rect&gt;</code>，只用平滑路径与几何体。彩色版沿用主页四个棱镜色 <code>#2ec5f4</code> <code>#8b7bf7</code> <code>#ff8fb7</code> <code>#ffb18c</code>；单色版继承 <code>currentColor</code>，可直接放进深色导航、浅色页脚与 16px favicon。</p></article>
      <article><h3>语义来源</h3><p>三段容器（8 B 头长 · 对齐到 8 字节的 JSON 头部 · 连续张量字节）、零拷贝视图（只切片不复制）、分片清单（一份索引路由到多个分片文件）、15 种标量 dtype 组成的光谱。</p></article>
      <article><h3>评审方式</h3><p>每张卡片依次给出深 / 浅两套大样、64 → 16px 尺寸阶梯、导航与页脚组合锁定、浏览器标签页 favicon 实景，以及这一枚的短板。回复字母即可选定，也可以指定两枚的局部混合。</p></article>
    </div>
    <div class="current">
      <div class="old"><img src="svg/old-logo.svg" alt="替换前的旧 logo"></div>
      <div>
        <p class="tag">替换前 · 旧 docs/assets/logo.svg</p>
        <p><b>一条自由曲线绕成的螺旋。</b>35px 导航尺寸下笔画相互挤压，形状与“容器 / 切片 / 分片”没有可读的对应关系；单色页脚里只剩一条看不清起止的弧线。下面的五枚都改为有明确几何规则的构造。</p>
      </div>
    </div>
  </section>
  {cands}
  <section class="sec" id="compare">
    <div class="sec-rule"><b>横向对照</b><span>五维评分与辨识风险</span></div>
    <h2>五枚放在<em>同一张评审桌上。</em></h2>
    {table}
  </section>
  <section class="sec" id="pick">
    <div class="sec-rule"><b>怎么选</b><span>按语义重心对应</span></div>
    <h2>先定语义重心，<em>再挑外形。</em></h2>
    <div class="pick">{picks}</div>
  </section>
  <section class="sec" id="landing">
    <div class="sec-rule"><b>选定之后</b><span>落地清单 · 已按 E 优化版执行</span></div>
    <h2>一枚定了，<em>全站跟着换。</em></h2>
    <ol class="checklist">{checks}</ol>
  </section>
</main>
<footer>
  <div class="lab-wrap foot-row">
    <span><b>moonsft logo lab</b> · 最终选定 E 分束棱镜（等角 34° 扇面优化），已落地 docs/assets/logo.svg 与四个页面</span>
    <span>svg/a-strata · b-refracted-s · c-core-ring · d-moon-slice · e-split-beam</span>
  </div>
</footer>
<script>{JS}</script>
</body>
</html>
"""


if __name__ == "__main__":
    write_svgs()
    (ROOT / "index.html").write_text(page_html(), encoding="utf-8")
    print("wrote", len(CANDS) * 2, "svgs and index.html")
