// ==UserScript==
// @name 迷你白噪音
// @description 把 A Soft Murmur 变成刘海里的迷你混音台：一键场景、逐轨调音、播放与静音
// @version 1.0.0
// @url https://asoftmurmur.com/
// @match https://asoftmurmur.com/
// @match https://asoftmurmur.com/*
// @run-at document-end
// @grant none
// ==/UserScript==
(() => {
  'use strict';
  const ROOT_ID = 'sd-ambient';
  if (document.getElementById(ROOT_ID) || window.__sdAmbientPending) return;
  if (location.pathname !== '/' && location.pathname !== '') return;

  const NS = 'http://www.w3.org/2000/svg';
  const TRACKS = {
    rain:       { name: '雨声',   icon: ['M5 4.5c-1.7 0-3 1.3-3 3 0 1.4 1 2.6 2.3 2.9', 'M5 4.5c.6-1.6 2.1-2.6 3.8-2.6 2 0 3.7 1.4 4.1 3.3 1.7.1 3.1 1.5 3.1 3.2 0 1.8-1.4 3.1-3.1 3.1H4.3', 'M6 14l-1 3', 'M10 14l-1 3', 'M14 14l-1 3'] },
    thunder:    { name: '雷声',   icon: ['M4.5 10.5A3 3 0 0 1 5 4.6 4.2 4.2 0 0 1 13 4a3.2 3.2 0 0 1 2.5 6.5H4.5z', 'M10.5 10l-2.2 4h2.6L9 18'] },
    waves:      { name: '海浪',   icon: ['M2 7.5c1.6-1.8 3.4-1.8 5 0s3.4 1.8 5 0 3.4-1.8 5 0', 'M2 11.5c1.6-1.8 3.4-1.8 5 0s3.4 1.8 5 0 3.4-1.8 5 0', 'M2 15.5c1.6-1.8 3.4-1.8 5 0s3.4 1.8 5 0 3.4-1.8 5 0'] },
    wind:       { name: '风声',   icon: ['M2.5 7h9a2.2 2.2 0 1 0-2.2-2.2', 'M2.5 11h13a2.2 2.2 0 1 1-2.2 2.2', 'M2.5 15h6.5'] },
    fire:       { name: '壁炉',   icon: ['M10 2.5c.6 3 4.5 4.6 4.5 9a4.5 4.5 0 0 1-9 0c0-2 .9-3.2 1.8-4.2.2 1.2.8 2 1.6 2.3C8.3 7.3 9 5 10 2.5z', 'M10 17.5a2 2 0 0 1-2-2c0-1.2 1.2-1.8 2-3.3.8 1.5 2 2.1 2 3.3a2 2 0 0 1-2 2z'] },
    birds:      { name: '鸟鸣',   icon: ['M2.5 12.8c2.6.2 4.4-1 5.6-3.1.8-1.4 2-2.2 3.5-2.2 1.9 0 3.2 1.3 3.4 3l2.5 1.2-2.4.9c-.3 2.9-2.6 4.9-5.6 4.9-1.6 0-3-.5-4-1.4', 'M9.6 17.2 8.8 19', 'M12.2 7.6c.3-1.3 1.2-2.2 2.5-2.5', 'M12.7 10.3h.01'] },
    crickets:   { name: '虫鸣',   icon: ['M7 11.5c0-1.9 1.3-3.3 3-3.3s3 1.4 3 3.3v2.2c0 1.9-1.3 3.3-3 3.3s-3-1.4-3-3.3z', 'M10 8.2V6.4', 'M8.6 6.8 7.4 5.4', 'M11.4 6.8l1.2-1.4', 'M7 12.2 3.2 9.6c-.6 2.6.4 4.8 3.8 5.6', 'M13 12.2l3.8-2.6c.6 2.6-.4 4.8-3.8 5.6', 'M7.4 15.6 5.6 17.6', 'M12.6 15.6l1.8 2'] },
    people:     { name: '咖啡馆', icon: ['M3.5 7.5h10v4.2a4 4 0 0 1-4 4h-2a4 4 0 0 1-4-4z', 'M13.5 9h1.3a2 2 0 0 1 0 4h-1.5', 'M2.5 18h12', 'M6.5 2.5c-.6.8-.6 1.6 0 2.4', 'M10 2.5c-.6.8-.6 1.6 0 2.4'] },
    sbowl:      { name: '颂钵',   icon: ['M3.5 9.5h13a6.5 6.5 0 0 1-13 0z', 'M2.5 9.5h15', 'M10 16v1.8', 'M7 17.8h6', 'M15.5 3.2 12.6 8.6'] },
    whitenoise: { name: '白噪音', icon: ['M3 10v1', 'M5.3 7v7', 'M7.7 4.5v12', 'M10 8v5', 'M12.3 3v15', 'M14.7 6.5v8', 'M17 9v3'] }
  };
  const PRESETS = [
    { id: 'rainy',  name: '雨夜专注', short: '雨夜', mix: { rain: 0.72, thunder: 0.26, wind: 0.10 } },
    { id: 'cafe',   name: '咖啡馆',   short: '咖啡',  mix: { people: 0.72, rain: 0.22 } },
    { id: 'forest', name: '森林微风', short: '森林', mix: { birds: 0.56, wind: 0.40, crickets: 0.20 } },
    { id: 'beach',  name: '海边篝火', short: '海边', mix: { waves: 0.66, fire: 0.52, wind: 0.14 } }
  ];

  const site = {
    containers: () => [...document.querySelectorAll('.SoundList .SoundContainer')],
    keyOf(c) {
      const btn = c.querySelector('.imageContainer');
      if (!btn) return null;
      return [...btn.classList].find(k => k !== 'imageContainer' && k !== 'interactive') || null;
    },
    sliderOf: c => c.querySelector('.SoundSlider input[type="range"]'),
    pb: () => document.querySelector('.PlayControls .pb'),
    playButton() { const pb = site.pb(); return pb ? pb.closest('button') : null; },
    muteButton: () => document.querySelector('.GlobalVolume .mute'),
    resetButton: () => document.querySelector('.PlayControls button.reset'),
    isPlaying() { const pb = site.pb(); return !!pb && pb.classList.contains('stop'); },
    isMuted() { const m = site.muteButton(); return !!m && /unmute/i.test(m.textContent || ''); },
    ready() { return site.containers().length > 0 && !!site.playButton(); }
  };
  const nativeValue = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');

  function trackList() {
    const out = [];
    for (const c of site.containers()) {
      const key = site.keyOf(c);
      const slider = site.sliderOf(c);
      if (!key || !slider) continue;
      const meta = TRACKS[key];
      const label = (c.querySelector('h3')?.textContent || key).trim();
      out.push({ key, slider, name: meta ? meta.name : label, icon: meta ? meta.icon : TRACKS.whitenoise.icon });
    }
    return out;
  }

  function setSiteVolume(slider, v) {
    const value = Math.max(0, Math.min(1, v));
    nativeValue.set.call(slider, String(Math.round(value * 100) / 100));
    slider.dispatchEvent(new Event('input', { bubbles: true }));
    slider.dispatchEvent(new Event('change', { bubbles: true }));
  }

  function el(tag, cls, text) {
    const node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text != null) node.textContent = text;
    return node;
  }
  function svg(paths, cls) {
    const s = document.createElementNS(NS, 'svg');
    s.setAttribute('viewBox', '0 0 20 20');
    s.setAttribute('aria-hidden', 'true');
    if (cls) s.setAttribute('class', cls);
    for (const d of paths) {
      const p = document.createElementNS(NS, 'path');
      p.setAttribute('d', d);
      s.append(p);
    }
    return s;
  }
  const ICON = {
    play: 'M7 4.6v10.8c0 .7.8 1.1 1.3.7l8-5.4c.5-.3.5-1.1 0-1.4l-8-5.4c-.5-.4-1.3 0-1.3.7z',
    pauseA: 'M6 4.5h2.6v11H6z', pauseB: 'M11.4 4.5H14v11h-2.6z',
    sound: ['M3 8v4h2.8L9.5 15V5L5.8 8z', 'M12 7.2a4 4 0 0 1 0 5.6', 'M14.2 5a7 7 0 0 1 0 10'],
    muted: ['M3 8v4h2.8L9.5 15V5L5.8 8z', 'M12.5 8l4 4', 'M16.5 8l-4 4'],
    reset: ['M4.2 10a5.8 5.8 0 1 0 1.8-4.2', 'M4 3.6v3.2h3.2']
  };

  function mount() {
    if (document.getElementById(ROOT_ID) || !site.ready()) return;
    const tracks = trackList();
    if (!tracks.length) return;

    const root = el('section');
    root.id = ROOT_ID;
    root.setAttribute('aria-label', '迷你白噪音');

    const header = el('header', 'sda-head');
    const brand = el('div', 'sda-brand');
    const logo = el('div', 'sda-logo');
    const eq = el('span', 'sda-eq');
    for (let i = 0; i < 4; i++) eq.append(el('i'));
    logo.append(eq);
    const titles = el('div', 'sda-titles');
    titles.append(el('strong', '', '迷你白噪音'));
    const status = el('span', 'sda-status');
    const dot = el('i', 'sda-dot');
    const statusText = el('span', 'sda-status-text', '已暂停');
    const statusShort = el('span', 'sda-status-short', '已暂停');
    status.append(dot, statusText, statusShort);
    titles.append(status);
    brand.append(logo, titles);

    const actions = el('div', 'sda-actions');
    const muteBtn = el('button', 'sda-icon-btn sda-mute');
    muteBtn.type = 'button';
    const resetBtn = el('button', 'sda-icon-btn sda-reset');
    resetBtn.type = 'button';
    resetBtn.title = '重置所有音轨';
    resetBtn.setAttribute('aria-label', '重置所有音轨');
    resetBtn.append(svg(ICON.reset));
    const playBtn = el('button', 'sda-play');
    playBtn.type = 'button';
    const collapseBtn = el('button', 'sda-collapse', '返回卡片');
    collapseBtn.type = 'button';
    actions.append(muteBtn, resetBtn, playBtn, collapseBtn);
    header.append(brand, actions);

    const presetBar = el('div', 'sda-presets');
    presetBar.setAttribute('role', 'group');
    presetBar.setAttribute('aria-label', '场景预设');
    const presetBtns = PRESETS.map(p => {
      const b = el('button', 'sda-chip');
      b.append(el('span', 'sda-chip-full', p.name), el('span', 'sda-chip-short', p.short));
      b.title = p.name;
      b.setAttribute('aria-label', p.name);
      b.type = 'button';
      b.dataset.preset = p.id;
      presetBar.append(b);
      return b;
    });

    const list = el('div', 'sda-list');
    const rows = new Map();
    for (const t of tracks) {
      const row = el('div', 'sda-row');
      row.dataset.key = t.key;
      const icon = el('span', 'sda-row-icon');
      icon.append(svg(t.icon));
      const name = el('span', 'sda-row-name', t.name);
      name.title = t.name;
      const range = el('input', 'sda-range');
      range.type = 'range';
      range.min = '0'; range.max = '1'; range.step = '0.02';
      range.setAttribute('aria-label', t.name + ' 音量');
      const pct = el('span', 'sda-pct', '0');
      row.append(icon, name, range, pct);
      list.append(row);
      rows.set(t.key, { row, range, pct, site: t.slider });

      range.addEventListener('input', () => {
        mixToken++;
        const r = rows.get(t.key);
        if (r && r.site) setSiteVolume(r.site, parseFloat(range.value));
        paintRow(t.key);
        paintPresets();
      });
    }

    const footer = el('footer', 'sda-foot');
    const hint = el('span', 'sda-hint', 'A Soft Murmur');
    const toggle = el('button', 'sda-toggle');
    toggle.type = 'button';
    toggle.setAttribute('aria-pressed', 'false');
    const toggleLabel = el('span', '', '展开原页');
    const sw = el('i', 'sda-switch');
    toggle.append(toggleLabel, sw);
    footer.append(hint, toggle);

    root.append(header, presetBar, list, footer);

    const style = el('style');
    style.textContent = CSS;
    document.head.append(style);
    document.body.append(root);

    function paintRow(key) {
      const r = rows.get(key);
      if (!r) return;
      const v = parseFloat(r.site.value) || 0;
      if (document.activeElement !== r.range || Math.abs(parseFloat(r.range.value) - v) > 0.001) r.range.value = String(v);
      r.range.style.setProperty('--p', (v * 100).toFixed(1) + '%');
      r.pct.textContent = v > 0 ? String(Math.round(v * 100)) : '–';
      r.row.classList.toggle('is-active', v > 0);
    }
    function currentMix() {
      const m = {};
      for (const [k, r] of rows) m[k] = parseFloat(r.site.value) || 0;
      return m;
    }
    function paintPresets() {
      const cur = currentMix();
      let matched = null;
      for (const p of PRESETS) {
        const ok = [...rows.keys()].every(k => Math.abs((cur[k] || 0) - (p.mix[k] || 0)) < 0.011);
        if (ok) { matched = p.id; break; }
      }
      for (const b of presetBtns) {
        const on = b.dataset.preset === matched;
        b.classList.toggle('is-on', on);
        b.setAttribute('aria-pressed', on ? 'true' : 'false');
      }
    }
    let lastPlayIcon = null;
    let lastMuteIcon = null;
    function paintTransport() {
      const playing = site.isPlaying();
      const muted = site.isMuted();
      root.classList.toggle('is-playing', playing);
      root.classList.toggle('is-muted', muted);
      if (lastPlayIcon !== playing) {
        playBtn.replaceChildren(playing ? svg([ICON.pauseA, ICON.pauseB]) : svg([ICON.play], 'sda-play-tri'));
        lastPlayIcon = playing;
      }
      playBtn.setAttribute('aria-label', playing ? '暂停' : '播放');
      playBtn.title = playing ? '暂停' : '播放';
      if (lastMuteIcon !== muted) {
        muteBtn.replaceChildren(svg(muted ? ICON.muted : ICON.sound));
        lastMuteIcon = muted;
      }
      muteBtn.setAttribute('aria-label', muted ? '取消静音' : '静音');
      muteBtn.title = muted ? '取消静音' : '静音';
      muteBtn.classList.toggle('is-on', muted);
      const active = [...rows.values()].filter(r => (parseFloat(r.site.value) || 0) > 0).length;
      statusText.textContent = muted && playing ? '已静音' : playing ? (active ? '播放中 · ' + active + ' 条音轨' : '播放中 · 未选择音轨') : '已暂停';
      statusShort.textContent = muted && playing ? '已静音' : playing ? '播放中' : '已暂停';
    }
    function syncAll() {
      for (const k of rows.keys()) paintRow(k);
      paintPresets();
      paintTransport();
    }
    let mixToken = 0;
    function applyMix(mix, done, existingToken, skipKey) {
      const token = existingToken != null ? existingToken : ++mixToken;
      const entries = [...rows.entries()].filter(([k]) => k !== skipKey);
      let i = 0;
      const step = () => {
        if (token !== mixToken) return;
        if (i >= entries.length) { done(); return; }
        const [k, r] = entries[i++];
        const target = mix[k] || 0;
        if (Math.abs((parseFloat(r.site.value) || 0) - target) < 0.001) { step(); return; }
        setSiteVolume(r.site, target);
        paintRow(k);
        setTimeout(step, 70);
      };
      setTimeout(step, 70);
    }
    function syncSoon() {
      syncAll();
      requestAnimationFrame(syncAll);
      setTimeout(syncAll, 120);
      setTimeout(syncAll, 500);
    }

    playBtn.addEventListener('click', () => { site.playButton()?.click(); syncSoon(); });
    muteBtn.addEventListener('click', () => { site.muteButton()?.click(); syncSoon(); });
    resetBtn.addEventListener('click', () => { mixToken++; site.resetButton()?.click(); syncSoon(); });
    for (const b of presetBtns) {
      b.addEventListener('click', () => {
        const p = PRESETS.find(x => x.id === b.dataset.preset);
        if (!p) return;
        const token = ++mixToken;
        // 在点击事件同步阶段取消静音、写入首条非零音轨并触发播放，保留 WKWebView 用户手势激活
        if (site.isMuted()) site.muteButton()?.click();
        let firstKey = null;
        for (const [k, r] of rows) {
          const target = p.mix[k] || 0;
          if (target > 0) {
            firstKey = k;
            if (Math.abs((parseFloat(r.site.value) || 0) - target) >= 0.001) {
              setSiteVolume(r.site, target);
              paintRow(k);
            }
            break;
          }
        }
        if (!site.isPlaying()) site.playButton()?.click();
        paintPresets();
        paintTransport();
        // 原站在同一时刻收到多条滑块更新时只会应用其中一部分，其余音轨错峰写入
        applyMix(p.mix, () => {
          syncSoon();
        }, token, firstKey);
      });
    }
    const setOriginal = open => {
      document.body.classList.toggle('sd-ambient-original', open);
      toggle.setAttribute('aria-pressed', open ? 'true' : 'false');
      toggleLabel.textContent = open ? '收起原页' : '展开原页';
      if (!open) list.scrollTop = 0;
      syncSoon();
    };
    collapseBtn.addEventListener('click', () => setOriginal(false));
    toggle.addEventListener('click', () => {
      setOriginal(!document.body.classList.contains('sd-ambient-original'));
    });

    function isOwnNode(node) {
      if (!node) return false;
      const elem = node.nodeType === 1 ? node : node.parentElement;
      return !!(elem && elem.closest && elem.closest('#' + ROOT_ID));
    }
    const observer = new MutationObserver((records) => {
      if (records.every((m) => isOwnNode(m.target))) return;
      if ([...rows.values()].some(r => !r.site.isConnected)) {
        const fresh = trackList();
        for (const t of fresh) { const r = rows.get(t.key); if (r) r.site = t.slider; }
      }
      syncAll();
    });
    const app = document.getElementById('App') || document.body;
    observer.observe(app, { subtree: true, childList: true, attributes: true, attributeFilter: ['class', 'value'], characterData: true });
    setInterval(syncAll, 1500);

    syncAll();
  }

  const CSS = String.raw`
body:has(> #sd-ambient):not(.sd-ambient-original){margin:0!important;overflow-x:hidden}
body:has(> #sd-ambient):not(.sd-ambient-original)>:not(#sd-ambient){display:none!important}
body.sd-ambient-original:has(> #sd-ambient){padding-top:44px!important}
#sd-ambient{
  --bg:#f3f4f8; --card:rgba(255,255,255,.82); --line:rgba(60,60,67,.10);
  --text:#1c1c1e; --sub:#6e6e73; --muted:#a1a1a6;
  --accent:#6c5ce7; --accent2:#8e7cff; --accent-soft:rgba(108,92,231,.12);
  --track:rgba(60,60,67,.13); --shadow:0 1px 2px rgba(20,20,40,.05),0 6px 18px rgba(20,20,40,.06);
  position:relative;box-sizing:border-box;width:100%;height:100vh;height:100dvh;
  display:flex;flex-direction:column;overflow:hidden;
  font:13px/1.3 -apple-system,BlinkMacSystemFont,"SF Pro Text","PingFang SC","Helvetica Neue",sans-serif;
  color:var(--text);-webkit-font-smoothing:antialiased;
  background:
    radial-gradient(120% 70% at 0% 0%,rgba(142,124,255,.20),transparent 60%),
    radial-gradient(90% 60% at 100% 0%,rgba(94,170,255,.16),transparent 60%),
    var(--bg);
}
#sd-ambient *,#sd-ambient *::before,#sd-ambient *::after{box-sizing:border-box}
body.sd-ambient-original>#sd-ambient{position:fixed;top:0;left:0;right:0;height:44px;z-index:2147483647;border-bottom:1px solid var(--line);box-shadow:0 4px 16px rgba(0,0,0,.08)}
body.sd-ambient-original>#sd-ambient>:not(.sda-head){display:none}
#sd-ambient button{font:inherit;color:inherit;border:0;padding:0;margin:0;background:transparent;cursor:pointer;-webkit-tap-highlight-color:transparent}
#sd-ambient button:focus-visible,#sd-ambient input:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
#sd-ambient svg{display:block;width:100%;height:100%;fill:none;stroke:currentColor;stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}

.sda-head{flex:none;display:flex;align-items:center;gap:8px;padding:10px 12px 8px}
.sda-brand{display:flex;align-items:center;gap:9px;min-width:0;flex:1}
.sda-logo{flex:none;width:32px;height:32px;border-radius:9px;display:grid;place-items:center;color:#fff;
  background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 3px 8px rgba(108,92,231,.35),inset 0 1px 0 rgba(255,255,255,.3)}
.sda-eq{display:flex;align-items:center;gap:2px;height:16px}
.sda-eq i{display:block;width:2.5px;border-radius:2px;background:#fff;height:5px;transition:height .3s}
.sda-eq i:nth-child(1){height:7px}.sda-eq i:nth-child(2){height:14px}.sda-eq i:nth-child(3){height:10px}.sda-eq i:nth-child(4){height:5px}
.is-playing .sda-eq i{animation:sda-eq 1.1s ease-in-out infinite}
.is-playing .sda-eq i:nth-child(2){animation-delay:-.3s}.is-playing .sda-eq i:nth-child(3){animation-delay:-.6s}.is-playing .sda-eq i:nth-child(4){animation-delay:-.9s}
.is-playing.is-muted .sda-eq i{animation-play-state:paused}
@keyframes sda-eq{0%,100%{height:4px}50%{height:15px}}
.sda-titles{display:flex;flex-direction:column;min-width:0;gap:1px}
.sda-titles strong{font-size:14px;font-weight:650;letter-spacing:.1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sda-status{display:flex;align-items:center;gap:5px;font-size:11px;color:var(--sub);white-space:nowrap;overflow:hidden}
.sda-status span{overflow:hidden;text-overflow:ellipsis}
.sda-dot{flex:none;width:6px;height:6px;border-radius:50%;background:var(--muted)}
.is-playing .sda-dot{background:#34c759;box-shadow:0 0 0 0 rgba(52,199,89,.55);animation:sda-breathe 1.8s ease-out infinite}
.is-playing.is-muted .sda-dot{background:#ff9f0a;animation:none}
@keyframes sda-breathe{0%{box-shadow:0 0 0 0 rgba(52,199,89,.55)}70%{box-shadow:0 0 0 5px rgba(52,199,89,0)}100%{box-shadow:0 0 0 0 rgba(52,199,89,0)}}
.sda-actions{flex:none;display:flex;align-items:center;gap:4px}
#sd-ambient .sda-icon-btn{width:28px;height:28px;border-radius:50%;display:grid;place-items:center;color:var(--sub);transition:background .15s,color .15s,transform .1s}
.sda-icon-btn svg{width:16px;height:16px}
#sd-ambient .sda-icon-btn:hover{background:var(--accent-soft);color:var(--accent)}
.sda-icon-btn:active{transform:scale(.92)}
#sd-ambient .sda-icon-btn.is-on{background:rgba(255,159,10,.16);color:#ff9f0a}
#sd-ambient .sda-play{position:relative;width:34px;height:34px;margin-left:2px;border-radius:50%;display:grid;place-items:center;color:#fff!important;
  background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 3px 10px rgba(108,92,231,.38),inset 0 1px 0 rgba(255,255,255,.28);
  transition:transform .12s,box-shadow .2s}
.sda-play svg{width:17px;height:17px;fill:currentColor;stroke:none}
.sda-play svg.sda-play-tri{transform:translateX(1px)}
#sd-ambient .sda-play:hover{transform:scale(1.05)}
#sd-ambient .sda-play:active{transform:scale(.94)}
.is-playing .sda-play::after{content:"";position:absolute;inset:-3px;border-radius:50%;border:2px solid rgba(108,92,231,.45);animation:sda-ring 2.2s ease-out infinite}
@keyframes sda-ring{0%{transform:scale(.92);opacity:.9}100%{transform:scale(1.22);opacity:0}}

.sda-presets{flex:none;display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:5px;padding:2px 12px 8px}
#sd-ambient .sda-chip{min-width:0;height:26px;padding:0 4px;border-radius:13px;font-size:11.5px;font-weight:550;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;
  color:var(--text);background:var(--card);border:1px solid var(--line)!important;box-shadow:0 1px 1px rgba(20,20,40,.03);
  transition:background .15s,color .15s,transform .1s,box-shadow .15s}
#sd-ambient .sda-chip:hover{background:var(--accent-soft);color:var(--accent)}
#sd-ambient .sda-chip:active{transform:scale(.96)}
#sd-ambient .sda-chip.is-on{color:#fff;background:linear-gradient(145deg,var(--accent2),var(--accent));border-color:transparent!important;box-shadow:0 2px 8px rgba(108,92,231,.32)}

.sda-list{flex:1;min-height:0;overflow-y:auto;overflow-x:hidden;margin:0 10px;padding:2px 4px;border-radius:14px;
  background:var(--card);border:1px solid var(--line);box-shadow:var(--shadow);-webkit-backdrop-filter:blur(18px) saturate(1.4);backdrop-filter:blur(18px) saturate(1.4);
  scrollbar-width:thin;scrollbar-color:rgba(120,120,128,.35) transparent;display:flex;flex-direction:column}
.sda-list::-webkit-scrollbar{width:4px}
.sda-list::-webkit-scrollbar-thumb{background:rgba(120,120,128,.35);border-radius:2px}
.sda-row{flex:1 0 22px;display:grid;grid-template-columns:22px 48px minmax(0,1fr) 24px;align-items:center;gap:6px;padding:0 6px;border-radius:9px;transition:background .2s}
.sda-row-icon{width:22px;height:22px;border-radius:7px;display:grid;place-items:center;color:var(--muted);background:rgba(120,120,128,.10);transition:color .2s,background .2s}
.sda-row-icon svg{width:15px;height:15px}
.sda-row.is-active .sda-row-icon{color:#fff;background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 1px 4px rgba(108,92,231,.3)}
.sda-row-name{font-size:12.5px;color:var(--sub);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;transition:color .2s}
.sda-row.is-active .sda-row-name{color:var(--text);font-weight:600}
.sda-pct{font-size:11px;font-variant-numeric:tabular-nums;text-align:right;color:var(--muted)}
.sda-row.is-active .sda-pct{color:var(--accent);font-weight:600}

.sda-range{-webkit-appearance:none;appearance:none;width:100%;min-width:0;height:22px;margin:0;padding:0;background:transparent;cursor:pointer;--p:0%}
.sda-range::-webkit-slider-runnable-track{height:5px;border-radius:3px;background:linear-gradient(90deg,var(--accent2),var(--accent)) 0/var(--p) 100% no-repeat,var(--track)}
.sda-range::-webkit-slider-thumb{-webkit-appearance:none;appearance:none;width:15px;height:15px;margin-top:-5px;border-radius:50%;background:#fff;border:.5px solid rgba(0,0,0,.06);
  box-shadow:0 1px 3px rgba(0,0,0,.22),0 0 0 .5px rgba(0,0,0,.08);transition:transform .12s}
.sda-range:hover::-webkit-slider-thumb{transform:scale(1.1)}
.sda-range:active::-webkit-slider-thumb{transform:scale(1.18)}
.sda-range::-moz-range-track{height:5px;border-radius:3px;background:var(--track)}
.sda-range::-moz-range-progress{height:5px;border-radius:3px;background:var(--accent)}
.sda-range::-moz-range-thumb{width:15px;height:15px;border-radius:50%;background:#fff;border:.5px solid rgba(0,0,0,.08);box-shadow:0 1px 3px rgba(0,0,0,.22)}

.sda-foot{flex:none;display:flex;align-items:center;justify-content:space-between;padding:6px 14px 7px}
.sda-hint{font-size:10.5px;color:var(--muted);letter-spacing:.2px}
#sd-ambient .sda-toggle{display:flex;align-items:center;gap:6px;font-size:11px!important;color:var(--sub)!important;padding:2px 0!important}
#sd-ambient .sda-toggle:hover{color:var(--text)!important}
.sda-switch{position:relative;width:24px;height:14px;border-radius:7px;background:rgba(120,120,128,.28);transition:background .2s}
.sda-switch::after{content:"";position:absolute;top:1.5px;left:1.5px;width:11px;height:11px;border-radius:50%;background:#fff;box-shadow:0 1px 2px rgba(0,0,0,.25);transition:transform .2s}
.sda-toggle[aria-pressed="true"] .sda-switch{background:#34c759}
.sda-toggle[aria-pressed="true"] .sda-switch::after{transform:translateX(10px)}

.sda-chip-short{display:none}
.sda-status-short{display:none}
#sd-ambient .sda-collapse{display:none;height:26px;padding:0 11px;border-radius:13px;font-size:12px;font-weight:600;color:#fff;
  background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 2px 8px rgba(108,92,231,.32)}
body.sd-ambient-original #sd-ambient .sda-collapse{display:inline-flex;align-items:center}
body.sd-ambient-original #sd-ambient .sda-icon-btn,body.sd-ambient-original #sd-ambient .sda-play{display:none}

@media (max-width:260px){
  .sda-status-text{display:none}
  .sda-status-short{display:inline}
  .sda-chip-full{display:none}
  .sda-chip-short{display:inline}
  .sda-head{padding:9px 9px 7px;gap:6px}
  .sda-logo{width:28px;height:28px;border-radius:8px}
  .sda-titles strong{font-size:13px}
  #sd-ambient .sda-icon-btn{width:26px;height:26px}
  #sd-ambient .sda-play{width:32px;height:32px}
  .sda-presets{gap:4px;padding:2px 9px 7px}
  #sd-ambient .sda-chip{font-size:10.5px;padding:0 2px}
  .sda-list{margin:0 7px}
  .sda-row{grid-template-columns:20px 44px minmax(0,1fr) 22px;gap:5px;padding:0 4px}
  .sda-row-icon{width:20px;height:20px}
  .sda-row-name{font-size:12px}
  .sda-foot{padding:5px 11px 6px}
}
@media (max-height:320px){
  .sda-head{padding-top:7px;padding-bottom:5px}
  .sda-presets{padding-bottom:6px}
}
@media (prefers-color-scheme:dark){
  #sd-ambient{
    --bg:#151518; --card:rgba(44,44,48,.78); --line:rgba(255,255,255,.08);
    --text:#f5f5f7; --sub:#a1a1a8; --muted:#6e6e76;
    --accent:#8f80ff; --accent2:#a99bff; --accent-soft:rgba(143,128,255,.18);
    --track:rgba(235,235,245,.16); --shadow:0 1px 2px rgba(0,0,0,.3),0 8px 22px rgba(0,0,0,.28);
    background:
      radial-gradient(120% 70% at 0% 0%,rgba(124,104,255,.28),transparent 60%),
      radial-gradient(90% 60% at 100% 0%,rgba(60,130,230,.18),transparent 60%),
      var(--bg);
  }
  #sd-ambient .sda-chip{background:rgba(58,58,62,.8)}
  #sd-ambient .sda-chip:hover{background:var(--accent-soft)}
  #sd-ambient .sda-chip.is-on{background:linear-gradient(145deg,var(--accent2),#7b6cf0)}
  #sd-ambient .sda-row-icon{background:rgba(235,235,245,.08)}
  #sd-ambient .sda-row.is-active .sda-row-icon{background:linear-gradient(145deg,var(--accent2),#7b6cf0)}
  #sd-ambient .sda-range::-webkit-slider-thumb{background:#f2f2f7}
}
@media (prefers-reduced-motion:reduce){
  #sd-ambient *,#sd-ambient *::before,#sd-ambient *::after{animation:none!important;transition:none!important}
}
`;

  if (site.ready()) { mount(); return; }
  window.__sdAmbientPending = true;
  const waiter = new MutationObserver(() => {
    if (!site.ready()) return;
    waiter.disconnect();
    window.__sdAmbientPending = false;
    mount();
  });
  waiter.observe(document.documentElement, { childList: true, subtree: true });
  setTimeout(() => { waiter.disconnect(); window.__sdAmbientPending = false; }, 30000);
})();
