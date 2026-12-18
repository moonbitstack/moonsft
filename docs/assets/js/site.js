/* Site-wide behavior: four-state theme with IANA timezone scheduling,
   en/zh language switching, table-of-contents spy, tensor hover tracking,
   brand-mark draw and clipboard/drag guards. No external dependencies. */
(function () {
  "use strict";

  var root = document.documentElement;
  var THEME_KEY = "moonsft.theme";
  var TZ_KEY = "moonsft.tz";
  var LANG_KEY = "moonsft.lang";
  var THEMES = ["system", "light", "dark", "scheduled"];

  function storageGet(key) {
    try { return sessionStorage.getItem(key); } catch (e) { return null; }
  }
  function storageSet(key, value) {
    try { sessionStorage.setItem(key, value); } catch (e) { /* private mode */ }
  }
  function validTimezone(tz) {
    if (!tz) return false;
    try {
      new Intl.DateTimeFormat("en-US", { timeZone: tz }).format(new Date());
      return true;
    } catch (e) {
      return false;
    }
  }
  function browserTimezone() {
    try { return Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC"; }
    catch (e) { return "UTC"; }
  }
  function savedTimezone() {
    var tz = storageGet(TZ_KEY);
    return tz && validTimezone(tz) ? tz : browserTimezone();
  }
  function themeChoice() {
    var saved = storageGet(THEME_KEY);
    return THEMES.indexOf(saved) >= 0 ? saved : "system";
  }
  function zhActive() {
    return (root.lang || "").toLowerCase().indexOf("zh") === 0;
  }
  function hourIn(tz) {
    try {
      var parts = new Intl.DateTimeFormat("en-US", {
        timeZone: tz, hour: "2-digit", minute: "2-digit", hourCycle: "h23"
      }).formatToParts(new Date());
      var hour = 0, minute = 0;
      parts.forEach(function (p) {
        if (p.type === "hour") hour = Number(p.value) % 24;
        if (p.type === "minute") minute = Number(p.value);
      });
      return { hour: hour, minute: minute };
    } catch (e) {
      var now = new Date();
      return { hour: now.getHours(), minute: now.getMinutes() };
    }
  }
  function resolveTheme() {
    var choice = themeChoice();
    if (choice === "light" || choice === "dark") return choice;
    if (choice === "scheduled") {
      var hm = hourIn(savedTimezone());
      return hm.hour >= 7 && hm.hour < 19 ? "light" : "dark";
    }
    return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }

  var THEME_LABELS = {
    en: { system: "System", light: "Light", dark: "Dark", scheduled: "Scheduled" },
    zh: { system: "跟随系统", light: "浅色", dark: "深色", scheduled: "定时 07–19" }
  };

  function applyTheme() {
    var resolved = resolveTheme();
    root.setAttribute("data-theme", resolved);
    root.setAttribute("data-theme-choice", themeChoice());
    root.style.colorScheme = resolved;
    updateThemeControls();
  }

  function updateThemeControls() {
    var choice = themeChoice();
    var lang = zhActive() ? "zh" : "en";
    var labels = THEME_LABELS[lang];
    document.querySelectorAll("[data-theme-opt]").forEach(function (btn) {
      btn.setAttribute("aria-pressed", btn.getAttribute("data-theme-opt") === choice ? "true" : "false");
    });
    document.querySelectorAll("[data-theme-current]").forEach(function (el) {
      el.textContent = labels[choice];
    });
    document.querySelectorAll("[data-theme-trigger]").forEach(function (btn) {
      btn.setAttribute("aria-label", lang === "zh" ? "主题：" + labels[choice] : "Theme: " + labels[choice]);
    });
    updateTzStatus();
  }

  function updateTzStatus() {
    var status = document.querySelector("[data-tz-status]");
    if (!status) return;
    var zh = zhActive();
    var tz = savedTimezone();
    var hm = hourIn(tz);
    var time = String(hm.hour).padStart(2, "0") + ":" + String(hm.minute).padStart(2, "0");
    var isLight = hm.hour >= 7 && hm.hour < 19;
    status.classList.remove("is-bad");
    status.textContent = zh
      ? "当前时区 " + tz + " · 本地时间 " + time + " · 07:00–19:00 为浅色（当前" + (isLight ? "浅色" : "深色") + "）"
      : "Zone " + tz + " · local time " + time + " · light runs 07:00–19:00 (now " + (isLight ? "light" : "dark") + ")";
  }

  function commitTimezone(input) {
    var tz = (input.value || "").trim();
    var status = document.querySelector("[data-tz-status]");
    if (!validTimezone(tz)) {
      if (status) {
        status.classList.add("is-bad");
        status.textContent = zhActive()
          ? "无法识别的 IANA 时区，例如 Asia/Shanghai 或 Europe/London。"
          : "Unknown IANA time zone. Try Asia/Shanghai or Europe/London.";
      }
      return;
    }
    storageSet(TZ_KEY, tz);
    applyTheme();
  }

  function detectLang() {
    var saved = storageGet(LANG_KEY);
    if (saved === "zh" || saved === "en") return saved;
    var list = (navigator.languages && navigator.languages.length) ? navigator.languages : [navigator.language || "en"];
    for (var i = 0; i < list.length; i++) {
      var code = String(list[i] || "").toLowerCase();
      if (code.indexOf("zh") === 0) return "zh";
      if (code.indexOf("en") === 0) return "en";
    }
    return "en";
  }

  function applyLang(lang, persist) {
    if (persist) storageSet(LANG_KEY, lang);
    var zh = lang === "zh";
    root.lang = zh ? "zh-CN" : "en";
    document.querySelectorAll("[data-zh]").forEach(function (el) {
      if (!el.hasAttribute("data-en")) el.setAttribute("data-en", el.textContent);
      el.textContent = zh ? el.getAttribute("data-zh") : el.getAttribute("data-en");
    });
    document.querySelectorAll("[data-zh-html]").forEach(function (el) {
      if (!el.hasAttribute("data-en-html")) el.setAttribute("data-en-html", el.innerHTML);
      el.innerHTML = zh ? el.getAttribute("data-zh-html") : el.getAttribute("data-en-html");
    });
    document.querySelectorAll("[data-zh-placeholder]").forEach(function (el) {
      if (!el.hasAttribute("data-en-placeholder")) el.setAttribute("data-en-placeholder", el.getAttribute("placeholder") || "");
      el.setAttribute("placeholder", zh ? el.getAttribute("data-zh-placeholder") : el.getAttribute("data-en-placeholder"));
    });
    document.querySelectorAll("[data-zh-aria]").forEach(function (el) {
      if (!el.hasAttribute("data-en-aria")) el.setAttribute("data-en-aria", el.getAttribute("aria-label") || "");
      el.setAttribute("aria-label", zh ? el.getAttribute("data-zh-aria") : el.getAttribute("data-en-aria"));
    });
    document.querySelectorAll("[data-zh-title]").forEach(function (el) {
      if (!el.hasAttribute("data-en-title")) el.setAttribute("data-en-title", el.getAttribute("title") || "");
      el.setAttribute("title", zh ? el.getAttribute("data-zh-title") : el.getAttribute("data-en-title"));
    });
    document.querySelectorAll("[data-lang]").forEach(function (btn) {
      var on = btn.getAttribute("data-lang") === (zh ? "zh" : "en");
      btn.classList.toggle("is-active", on);
      btn.setAttribute("aria-pressed", on ? "true" : "false");
    });
    updateThemeControls();
    var lux = document.querySelector("[data-lux]");
    if (lux) lux.dispatchEvent(new Event("input"));
    if (typeof window.moonsftAfterLang === "function") window.moonsftAfterLang(zh ? "zh" : "en");
  }

  function bindThemeDrawer() {
    var trigger = document.querySelector("[data-theme-trigger]");
    var drawer = document.querySelector("[data-theme-drawer]");
    if (!trigger || !drawer) return;
    function setOpen(open) {
      drawer.hidden = !open;
      trigger.setAttribute("aria-expanded", open ? "true" : "false");
    }
    trigger.addEventListener("click", function (ev) {
      ev.stopPropagation();
      setOpen(drawer.hidden);
    });
    document.addEventListener("click", function (ev) {
      if (drawer.hidden) return;
      if (drawer.contains(ev.target) || trigger.contains(ev.target)) return;
      setOpen(false);
    });
    document.addEventListener("keydown", function (ev) {
      if (ev.key === "Escape" && !drawer.hidden) { setOpen(false); trigger.focus(); }
    });
    document.querySelectorAll("[data-theme-opt]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        storageSet(THEME_KEY, btn.getAttribute("data-theme-opt"));
        applyTheme();
      });
    });
    var tzInput = drawer.querySelector("[data-tz-input]");
    if (tzInput) {
      tzInput.value = savedTimezone();
      tzInput.addEventListener("input", function () { commitTimezone(tzInput); });
      tzInput.addEventListener("change", function () { commitTimezone(tzInput); });
      tzInput.addEventListener("keydown", function (ev) {
        if (ev.key === "Enter") { ev.preventDefault(); commitTimezone(tzInput); }
      });
    }
  }

  function bindLanguage() {
    document.querySelectorAll("[data-lang]").forEach(function (btn) {
      btn.addEventListener("click", function () { applyLang(btn.getAttribute("data-lang"), true); });
    });
  }

  function bindScrollSpy() {
    document.querySelectorAll("[data-spy]").forEach(function (toc) {
      var links = Array.prototype.slice.call(toc.querySelectorAll('a[href^="#"]'));
      var targets = links.map(function (a) {
        return document.getElementById(a.getAttribute("href").slice(1));
      }).filter(Boolean);
      if (!targets.length) return;
      var map = {};
      links.forEach(function (a) { map[a.getAttribute("href").slice(1)] = a; });
      function activate(id) {
        links.forEach(function (a) { a.classList.toggle("is-active", a.getAttribute("href") === "#" + id); });
      }
      if ("IntersectionObserver" in window) {
        var seen = {};
        var io = new IntersectionObserver(function (entries) {
          entries.forEach(function (entry) {
            if (entry.isIntersecting) seen[entry.target.id] = true;
            else delete seen[entry.target.id];
          });
          for (var i = 0; i < targets.length; i++) {
            if (seen[targets[i].id]) { activate(targets[i].id); return; }
          }
        }, { rootMargin: "-18% 0px -68% 0px", threshold: 0 });
        targets.forEach(function (t) { io.observe(t); });
      }
      links.forEach(function (a) {
        a.addEventListener("click", function () { activate(a.getAttribute("href").slice(1)); });
      });
    });
  }

  function bindTensorTrace() {
    var hoverName = null;
    var pinnedName = null;
    function refresh() {
      document.querySelectorAll("[data-tensor]").forEach(function (el) {
        var name = el.getAttribute("data-tensor");
        el.classList.toggle("is-hot", name === hoverName || name === pinnedName);
      });
    }
    function bind(el) {
      el.addEventListener("pointerenter", function () { hoverName = el.getAttribute("data-tensor"); refresh(); });
      el.addEventListener("pointerleave", function () { if (hoverName === el.getAttribute("data-tensor")) { hoverName = null; refresh(); } });
      el.addEventListener("focus", function () { hoverName = el.getAttribute("data-tensor"); refresh(); });
      el.addEventListener("blur", function () { if (hoverName === el.getAttribute("data-tensor")) { hoverName = null; refresh(); } });
      el.addEventListener("click", function () {
        var name = el.getAttribute("data-tensor");
        pinnedName = pinnedName === name ? null : name;
        refresh();
      });
      el.addEventListener("keydown", function (ev) {
        if (ev.key === "Enter" || ev.key === " ") {
          ev.preventDefault();
          el.click();
        }
      });
    }
    function bindNew() {
      document.querySelectorAll("[data-tensor]").forEach(function (el) {
        if (el.__sftTraceBound) return;
        el.__sftTraceBound = true;
        bind(el);
      });
    }
    bindNew();
    window.moonsftRefreshTensorTrace = function () {
      bindNew();
      refresh();
    };
  }

  function bindHeroLight() {
    var stage = document.querySelector("[data-prism]");
    if (!stage) return;
    var field = stage.querySelector(".prism-field") || stage;
    var stack = stage.querySelector(".slab-stack");
    var lux = stage.querySelector("[data-lux]");
    var readout = stage.querySelector("[data-lux-readout]");
    var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!reduce) {
      field.addEventListener("pointermove", function (ev) {
        if (ev.pointerType === "touch") return;
        var r = field.getBoundingClientRect();
        var mx = ((ev.clientX - r.left) / r.width - 0.5) * 2;
        var my = ((ev.clientY - r.top) / r.height - 0.5) * 2;
        stage.style.setProperty("--mx", mx.toFixed(2));
        stage.style.setProperty("--my", my.toFixed(2));
        if (stack) stack.style.transform = "rotateY(" + (mx * 5).toFixed(2) + "deg) rotateX(" + (my * -3.6).toFixed(2) + "deg)";
      });
      field.addEventListener("pointerleave", function () {
        stage.style.setProperty("--mx", 0);
        stage.style.setProperty("--my", 0);
        if (stack) stack.style.transform = "";
      });
    }
    if (lux) {
      var applyLight = function () {
        var deg = Number(lux.value);
        if (!isFinite(deg)) deg = 0;
        var t = (deg + 45) / 90;
        stage.style.setProperty("--light", String(deg));
        stage.style.setProperty("--light-turn", (deg * 1.15).toFixed(1) + "deg");
        stage.style.setProperty("--tint-pos", (24 + t * 46).toFixed(1) + "%");
        stage.style.setProperty("--sheen-x", (-34 + t * 132).toFixed(1) + "%");
        stage.style.setProperty("--beam-rot", (deg * 0.8 - 2).toFixed(1) + "deg");
        stage.style.setProperty("--halo-x", (t * 34 - 17).toFixed(1) + "px");
        var label = (deg > 0 ? "+" : "") + deg + "\u00b0";
        if (readout) readout.textContent = label;
        var zhNow = (document.documentElement.lang || "").toLowerCase().indexOf("zh") === 0;
        lux.setAttribute("aria-valuetext", label + (zhNow ? " \u5149\u7167\u89d2\u5ea6" : " light angle"));
      };
      applyLight();
      lux.addEventListener("input", applyLight);
    }
  }

  function bindGuards() {
    document.addEventListener("dragstart", function (ev) {
      var t = ev.target;
      if (t && t.closest && t.closest("img, svg, canvas, a")) ev.preventDefault();
    });
    document.addEventListener("keydown", function (ev) {
      if (!(ev.key === "a" || ev.key === "A") || !(ev.ctrlKey || ev.metaKey) || ev.altKey) return;
      var t = ev.target;
      if (t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.isContentEditable)) return;
      var sel = window.getSelection ? window.getSelection() : null;
      var node = sel && sel.anchorNode;
      if (node) {
        var el = node.nodeType === 3 ? node.parentElement : node;
        var pre = el && el.closest ? el.closest("pre") : null;
        if (pre) {
          ev.preventDefault();
          var range = document.createRange();
          range.selectNodeContents(pre);
          sel.removeAllRanges();
          sel.addRange(range);
          return;
        }
      }
      ev.preventDefault();
    });
  }

  function bindMotion() {
    var mq = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
    if (mq && mq.addEventListener) mq.addEventListener("change", function () { if (themeChoice() === "system") applyTheme(); });
    setInterval(function () { if (themeChoice() === "scheduled") applyTheme(); }, 30000);
    document.addEventListener("visibilitychange", function () { if (!document.hidden) applyTheme(); });
  }

  /* Brand draw: Split Beam is the primary mark in every static asset. Each
     session also draws the alternates as live proofs of the same family:
     Refracted S 25%, Prism Strata 3%, Split Beam otherwise. The header mark
     and favicon swap together; the footer mark stays monochrome primary. */
  var MARK_KEY = "moonsft.mark";
  var MARK_A = '<defs><linearGradient id="sft-alt-a" x1="8" y1="53" x2="57" y2="11" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#2ec5f4"/><stop offset=".38" stop-color="#8b7bf7"/><stop offset=".7" stop-color="#ff8fb7"/><stop offset="1" stop-color="#ffb18c"/></linearGradient><linearGradient id="sft-alt-a-glass" x1="14" y1="13" x2="46" y2="34" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#ffffff" stop-opacity=".48"/><stop offset=".55" stop-color="#ffffff" stop-opacity=".12"/><stop offset="1" stop-color="#ffffff" stop-opacity=".04"/></linearGradient></defs><path d="M8 22.5 32 10.5 56 22.5v6.4L32 40.9 8 28.9Z" fill="url(#sft-alt-a)" fill-opacity=".84"/><path d="M8 30.3 32 42.3 56 30.3v4.4L32 46.7 8 34.7Z" fill="url(#sft-alt-a)" fill-opacity=".88"/><path d="M8 36.1 32 48.1 56 36.1v4.4L32 52.5 8 40.5Z" fill="url(#sft-alt-a)"/><path d="M32 10.5 56 22.5 32 34.5 8 22.5Z" fill="url(#sft-alt-a-glass)"/><ellipse cx="21.6" cy="19.4" rx="6.2" ry="1.35" transform="rotate(-26.57 21.6 19.4)" fill="#ffffff" fill-opacity=".6"/><circle cx="45.6" cy="21.3" r="1.5" fill="#ffffff" fill-opacity=".82"/>';
  var MARK_B = '<defs><linearGradient id="sft-alt-b" x1="15" y1="54" x2="50" y2="12" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#2ec5f4"/><stop offset=".38" stop-color="#8b7bf7"/><stop offset=".7" stop-color="#ff8fb7"/><stop offset="1" stop-color="#ffb18c"/></linearGradient></defs><g fill="none" stroke-linecap="round" stroke-linejoin="round" stroke-width="8.2"><path d="M44.3 15.06h-20a9 9 0 0 0 0 18h10a9 9 0 0 1 0 18h-20" stroke="#2ec5f4" stroke-opacity=".58"/><path d="M48.7 12.94h-20a9 9 0 0 0 0 18h10a9 9 0 0 1 0 18h-20" stroke="#ffb18c" stroke-opacity=".6"/><path d="M46.5 14h-20a9 9 0 0 0 0 18h10a9 9 0 0 1 0 18h-20" stroke="url(#sft-alt-b)"/></g>';

  function bindBrandDraw() {
    var pick = storageGet(MARK_KEY);
    if (pick !== "a" && pick !== "b" && pick !== "e") {
      var roll = Math.random();
      pick = roll < 0.03 ? "a" : roll < 0.28 ? "b" : "e";
      storageSet(MARK_KEY, pick);
    }
    if (pick === "e") return;
    var mark = pick === "a" ? MARK_A : MARK_B;
    var brand = document.querySelector(".brand svg");
    if (brand) brand.innerHTML = mark;
    var icon = document.querySelector('link[rel="icon"]');
    if (icon) {
      icon.setAttribute("href", "data:image/svg+xml," + encodeURIComponent(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" fill="none">' + mark + "</svg>"
      ));
    }
  }

  function boot() {
    applyTheme();
    bindBrandDraw();
    bindThemeDrawer();
    applyLang(detectLang(), false);
    bindLanguage();
    bindScrollSpy();
    bindTensorTrace();
    bindHeroLight();
    bindGuards();
    bindMotion();
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", boot);
  else boot();
})();
