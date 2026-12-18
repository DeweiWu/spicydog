// ==UserScript==
// @name         少数派精选
// @description  把少数派首页整理成杂志风精选列表，显示作者、点赞与评论，点击在默认浏览器打开
// @version      1.0.0
// @url          https://sspai.com/
// @match        https://sspai.com/
// @match        https://sspai.com/?*
// @run-at       document-end
// @grant        none
// @license      MIT
// ==/UserScript==
(() => {
  'use strict';
  if (window.__sdSspaiLoaded || document.getElementById('sd-sspai')) return;
  window.__sdSspaiLoaded = true;

  const TARGET = 18;          // 期望展示的文章数
  const MAX_PAGES = 3;        // 同源接口最多补抓页数（每页 10 篇）
  const API = '/api/v1/article/index/page/get';
  const CARD = 'article.comp__ArticleCard';
  const SVG_NS = 'http://www.w3.org/2000/svg';

  const state = {
    dom: [],          // 从页面 DOM 抓到的文章（保持原站顺序）
    api: new Map(),   // key -> 接口数据（点赞、评论、时间、标签）
    apiOrder: [],     // 接口返回顺序的 key
    fetchedAt: 0,
    items: [],
    rendered: false,
    showOriginal: false,
    loading: false,
  };

  // ---------- 工具 ----------
  const clean = (s) => String(s || '').replace(/\s+/g, ' ').trim();

  function safeUrl(href) {
    if (!href) return null;
    try {
      const u = new URL(href, location.href);
      if (!/^https?:$/.test(u.protocol) || u.username || u.password) return null;
      return u;
    } catch (_) { return null; }
  }

  // 仅接受少数派站内文章：/post/<id> 或 /prime/story/<slug>
  function articleKey(u) {
    if (!u || u.hostname !== 'sspai.com') return null;
    let m = u.pathname.match(/^\/post\/(\d+)\/?$/);
    if (m) return 'post:' + m[1];
    m = u.pathname.match(/^\/prime\/story\/([A-Za-z0-9_-]+)\/?$/);
    if (m) return 'prime:' + m[1];
    return null;
  }

  function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
  }

  function icon(paths, cls) {
    const svg = document.createElementNS(SVG_NS, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    if (cls) svg.setAttribute('class', cls);
    for (const d of paths) {
      const p = document.createElementNS(SVG_NS, 'path');
      p.setAttribute('d', d);
      svg.append(p);
    }
    return svg;
  }
  const ICON_HEART = ['M12 20.3s-7.2-4.4-9.3-8.6C1.2 8.6 3 5 6.4 5c2 0 3.4 1 4.1 2.2l1.5 1.6 1.5-1.6C14.2 6 15.6 5 17.6 5c3.4 0 5.2 3.6 3.7 6.7-2.1 4.2-9.3 8.6-9.3 8.6z'];
  const ICON_CHAT = ['M21 11.5a8.4 8.4 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.4 8.4 0 0 1-3.8-.9L3 21l1.9-5.7a8.4 8.4 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.4 8.4 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z'];
  const ICON_REFRESH = ['M20 12a8 8 0 1 1-2.34-5.66', 'M20 4v5h-5'];

  function fmtTime(ts) {
    if (!ts) return '';
    const d = new Date(ts * 1000);
    const now = new Date();
    const day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
    const diff = Math.round((day(now) - day(d)) / 86400000);
    const hm = String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
    if (diff === 0) return '今天 ' + hm;
    if (diff === 1) return '昨天 ' + hm;
    if (diff === 2) return '前天 ' + hm;
    if (d.getFullYear() === now.getFullYear()) return (d.getMonth() + 1) + '/' + d.getDate();
    return d.getFullYear() + '/' + (d.getMonth() + 1) + '/' + d.getDate();
  }

  const fmtNum = (n) => (n >= 10000 ? (n / 10000).toFixed(1).replace(/\.0$/, '') + 'w' : String(n));

  function openExternal(url) {
    try {
      if (window.SpicyDog && typeof window.SpicyDog.openInBrowser === 'function') {
        window.SpicyDog.openInBrowser(url);
        return;
      }
    } catch (_) { /* 回退到新窗口 */ }
    window.open(url, '_blank', 'noopener');
  }

  // ---------- 抓取：页面 DOM ----------
  function scrapeDom() {
    const out = [];
    const seen = new Set();
    for (const card of document.querySelectorAll(CARD)) {
      if (card.closest('.comboRecommendCard, .shortContentGroup, #sd-sspai')) continue;
      const link = card.querySelector('a.article__card__link') || card.querySelector('a[href]');
      const u = safeUrl(link && link.getAttribute('href'));
      const key = articleKey(u);
      if (!key || seen.has(key)) continue;
      const title = clean(card.querySelector('.article__card__title')?.textContent);
      if (!title) continue;
      const corner = clean(card.querySelector('.article__card__corner span')?.textContent);
      if (/广告|推广|赞助/.test(corner)) continue;
      if (link.hasAttribute('data-ad') || card.querySelector('[class*="advert"], [class*="Advert"]')) continue;
      seen.add(key);
      out.push({
        key,
        url: u.origin + u.pathname,
        title,
        author: clean(card.querySelector('.article__card__author__name')?.textContent),
        time: clean(card.querySelector('.article__card__publish')?.textContent),
        tag: corner,
        important: card.classList.contains('article__card--important'),
      });
    }
    return out;
  }

  // ---------- 抓取：同源公开接口（补足条数 + 点赞/评论） ----------
  async function fetchPage(offset, createdAt) {
    const ctrl = typeof AbortController === 'function' ? new AbortController() : null;
    const timer = ctrl ? setTimeout(() => ctrl.abort(), 8000) : null;
    try {
      const res = await fetch(API + '?limit=10&offset=' + offset + '&created_at=' + createdAt + (offset === 0 ? '&view=second' : ''), {
        credentials: 'same-origin',
        signal: ctrl ? ctrl.signal : undefined,
      });
      if (!res.ok) return [];
      const json = await res.json();
      return json && Array.isArray(json.data) ? json.data : [];
    } catch (_) {
      return [];
    } finally {
      if (timer) clearTimeout(timer);
    }
  }

  function parseCount(v) {
    if (typeof v === 'number') return Number.isFinite(v) ? v : null;
    if (typeof v === 'string' && v.trim() !== '') {
      const n = Number(v);
      return Number.isFinite(n) ? n : null;
    }
    return null;
  }

  function absorbApi(list, targetApi, targetOrder) {
    let added = 0;
    for (const a of list) {
      if (!a || typeof a !== 'object') continue;
      const id = Number(a.id);
      const title = clean(a.title);
      if (!Number.isInteger(id) || id <= 0 || !title) continue;
      if (clean(a.advertisement_url)) continue; // 广告 / 推广
      const slug = typeof a.slug === 'string' ? a.slug.trim() : '';
      const isPrime = /^[A-Za-z0-9_-]+$/.test(slug) && slug !== '';
      const key = isPrime ? 'prime:' + slug : 'post:' + id;
      if (!targetApi.has(key)) targetOrder.push(key);
      targetApi.set(key, {
        key,
        url: 'https://sspai.com/' + (isPrime ? 'prime/story/' + slug : 'post/' + id),
        title,
        author: clean(a.author && a.author.nickname),
        time: fmtTime(Number(a.released_time)),
        tag: clean(a.corner && a.corner.name),
        likes: parseCount(a.like_count),
        comments: parseCount(a.comment_count),
      });
      added++;
    }
    return added;
  }

  function merge() {
    const items = [];
    const seen = new Set();
    const push = (base) => {
      if (!base || seen.has(base.key)) return;
      if (/广告|推广|赞助/.test(base.tag || '')) return;
      seen.add(base.key);
      const extra = state.api.get(base.key) || {};
      items.push({
        key: base.key,
        url: base.url,
        title: base.title,
        author: base.author || extra.author || '',
        time: base.time || extra.time || '',
        tag: base.tag || extra.tag || '',
        likes: extra.likes ?? null,
        comments: extra.comments ?? null,
        important: !!base.important,
      });
    };
    // 页面已渲染的文章优先，保持原站顺序
    for (const d of state.dom) push(d);
    // 不足时用接口顺序补足（接口与首页同源同序）
    for (const k of state.apiOrder) {
      if (items.length >= TARGET) break;
      push(state.api.get(k));
    }
    state.items = items.slice(0, Math.max(TARGET, 0));
  }

  async function loadApi(force) {
    if (state.loading) return;
    if (!force && Date.now() - state.fetchedAt < 60000 && state.api.size) return;
    state.loading = true;
    setBusy(true);
    try {
      const now = Math.floor(Date.now() / 1000);
      const nextApi = force ? new Map() : new Map(state.api);
      const nextOrder = force ? [] : state.apiOrder.slice();
      let absorbed = 0;
      for (let page = 0; page < MAX_PAGES; page++) {
        const list = await fetchPage(page * 10, now);
        if (!list.length) break;
        absorbed += absorbApi(list, nextApi, nextOrder);
        if (absorbed > 0 && nextApi.size > 0) {
          state.api = nextApi;
          state.apiOrder = nextOrder;
          state.fetchedAt = Date.now();
        }
        const dom = scrapeDom();
        if (dom.length) state.dom = dom;
        merge();
        if (state.rendered) renderList();
        if (state.items.length >= TARGET && page >= 1) break;
      }
    } finally {
      state.loading = false;
      setBusy(false);
    }
  }

  // ---------- 视图 ----------
  let root, listEl, countEl, refreshBtn, toggleBtn, backBtn;

  function setBusy(on) {
    if (refreshBtn) refreshBtn.classList.toggle('sd-busy', !!on);
  }

  function buildShell() {
    root = el('main');
    root.id = 'sd-sspai';

    const header = el('header', 'sd-head');
    header.append(el('span', 'sd-logo', '派'));
    const brand = el('div', 'sd-brand');
    brand.append(el('strong', '', '少数派'), el('span', 'sd-sub', '精选'));
    header.append(brand);

    const tools = el('div', 'sd-tools');
    countEl = el('span', 'sd-count', '');
    refreshBtn = el('button', 'sd-btn sd-refresh');
    refreshBtn.type = 'button';
    refreshBtn.title = '刷新';
    refreshBtn.setAttribute('aria-label', '刷新精选列表');
    refreshBtn.append(icon(ICON_REFRESH));
    refreshBtn.addEventListener('click', async () => {
      if (state.loading) return;
      const dom = scrapeDom();
      if (dom.length) state.dom = dom;
      await loadApi(true);
      merge();
      renderList();
      listEl.scrollTop = 0;
    });
    toggleBtn = el('button', 'sd-btn sd-toggle', '原站');
    toggleBtn.type = 'button';
    toggleBtn.title = '查看少数派原站页面';
    toggleBtn.addEventListener('click', () => setOriginal(true));
    tools.append(countEl, refreshBtn, toggleBtn);
    header.append(tools);

    listEl = el('div', 'sd-list');
    root.append(header, listEl);

    backBtn = el('button', 'sd-back', '返回精选');
    backBtn.type = 'button';
    backBtn.addEventListener('click', () => setOriginal(false));

    const style = el('style');
    style.id = 'sd-sspai-style';
    style.textContent = CSS;
    document.head.append(style);
    document.body.append(root, backBtn);
  }

  function metaItem(cls, svg, text) {
    const s = el('span', 'sd-mi ' + cls);
    if (svg) s.append(svg);
    s.append(el('span', '', text));
    return s;
  }

  let lastListFingerprint = '';
  function itemsFingerprint(items) {
    return items.map((it) => [it.url, it.title, it.author, it.time, it.likes ?? '', it.comments ?? '', it.tag].join('\u001f')).join('\u001e');
  }

  function renderList(force) {
    const items = state.items;
    if (!items.length) return;
    const fp = itemsFingerprint(items);
    if (!force && fp === lastListFingerprint && listEl.childElementCount > 0) return;
    lastListFingerprint = fp;
    listEl.replaceChildren();
    items.forEach((it, i) => {
      const row = el('article', 'sd-item' + (i < 3 ? ' sd-top' : ''));
      row.append(el('span', 'sd-rank', String(i + 1).padStart(2, '0')));
      const body = el('div', 'sd-body');
      const a = el('a', 'sd-title', it.title);
      a.href = it.url;
      a.target = '_blank';
      a.rel = 'noopener noreferrer';
      a.title = it.title;
      a.addEventListener('click', (e) => {
        if (e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
        e.preventDefault();
        e.stopPropagation();
        const u = safeUrl(it.url);
        if (u) openExternal(u.href);
      });
      body.append(a);

      const meta = el('div', 'sd-meta');
      if (it.tag) meta.append(el('span', 'sd-tag' + (/会员|试读/.test(it.tag) ? ' sd-tag-prime' : ''), it.tag));
      if (it.author) meta.append(el('span', 'sd-author', it.author));
      if (it.time) meta.append(el('span', 'sd-time', it.time));
      if (it.likes != null || it.comments != null) {
        const stats = el('span', 'sd-stats');
        if (it.likes != null) {
          const x = metaItem('sd-like', icon(ICON_HEART), fmtNum(it.likes));
          x.title = it.likes + ' 赞';
          stats.append(x);
        }
        if (it.comments != null) {
          const x = metaItem('sd-cmt', icon(ICON_CHAT), fmtNum(it.comments));
          x.title = it.comments + ' 条评论';
          stats.append(x);
        }
        meta.append(stats);
      }
      body.append(meta);
      row.append(body);
      // 点击整行空白处也打开文章
      row.addEventListener('click', (e) => {
        if (e.target.closest('a') || e.button !== 0) return;
        const u = safeUrl(it.url);
        if (u) openExternal(u.href);
      });
      listEl.append(row);
    });
    const end = el('div', 'sd-end', '— 已展示 ' + items.length + ' 篇精选 —');
    listEl.append(end);
    countEl.textContent = items.length + ' 篇';
  }

  function setOriginal(on) {
    state.showOriginal = !!on;
    document.documentElement.classList.toggle('sd-sspai-original', state.showOriginal);
  }

  function activate() {
    if (state.rendered || !state.items.length) return;
    buildShell();
    renderList();
    state.rendered = true;
    document.documentElement.classList.add('sd-sspai-on');
  }

  const CSS = `
html.sd-sspai-on:not(.sd-sspai-original):not(.sd-sspai-away),html.sd-sspai-on:not(.sd-sspai-original):not(.sd-sspai-away) body{margin:0!important;padding:0!important;overflow:hidden!important;background:#fbfaf8}
html.sd-sspai-on:not(.sd-sspai-original):not(.sd-sspai-away) body>:not(#sd-sspai):not(#sd-sspai-style){display:none!important}
html.sd-sspai-on .sd-back{display:none}
html.sd-sspai-original:not(.sd-sspai-away) body>.sd-back{display:block}
html.sd-sspai-original #sd-sspai{display:none!important}
html.sd-sspai-away #sd-sspai,html.sd-sspai-away body>.sd-back{display:none!important}
#sd-sspai{--bg:#fbfaf8;--fg:#1b1b1d;--sub:#6b6b70;--meta:#6f6f75;--line:rgba(27,27,29,.08);--red:#d7191a;--red-soft:rgba(215,25,26,.07);--badge-bg:rgba(215,25,26,.08);--badge-fg:#c0151a;--prime-bg:rgba(150,110,30,.1);--prime-fg:#8a6116;--head-bg:rgba(251,250,248,.92);
 position:fixed;inset:0;display:flex;flex-direction:column;background:var(--bg);color:var(--fg);
 font:14px/1.45 -apple-system,BlinkMacSystemFont,"PingFang SC","Hiragino Sans GB","Microsoft YaHei",sans-serif;-webkit-font-smoothing:antialiased;overflow:hidden}
#sd-sspai *{box-sizing:border-box}
#sd-sspai .sd-head{flex:none;display:flex;align-items:center;gap:9px;padding:11px 14px 10px;background:var(--head-bg);border-bottom:1px solid var(--line);-webkit-backdrop-filter:saturate(1.4) blur(12px);backdrop-filter:saturate(1.4) blur(12px)}
#sd-sspai .sd-logo{flex:none;width:24px;height:24px;border-radius:7px;background:var(--red);color:#fff;font:700 14px/24px -apple-system,"PingFang SC",sans-serif;text-align:center;box-shadow:0 1px 2px rgba(215,25,26,.28),inset 0 -1px 0 rgba(0,0,0,.08)}
#sd-sspai .sd-brand{display:flex;align-items:baseline;gap:6px;min-width:0}
#sd-sspai .sd-brand strong{font-family:"Songti SC","STSong","Noto Serif CJK SC","Source Han Serif SC",Georgia,serif;font-size:17px;font-weight:700;letter-spacing:.5px;white-space:nowrap}
#sd-sspai .sd-sub{font-size:11px;color:var(--red);letter-spacing:1px;font-weight:600;white-space:nowrap}
#sd-sspai .sd-sub::before{content:"· ";color:var(--sub)}
#sd-sspai .sd-tools{margin-left:auto;display:flex;align-items:center;gap:4px;flex:none}
#sd-sspai .sd-count{font:500 11px/1 ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--sub);margin-right:2px;white-space:nowrap}
#sd-sspai .sd-btn{appearance:none;border:0;background:transparent;color:var(--sub);cursor:pointer;border-radius:6px;padding:0;font:inherit;display:inline-flex;align-items:center;justify-content:center;transition:background .15s,color .15s}
#sd-sspai .sd-refresh{width:24px;height:24px}
#sd-sspai .sd-refresh svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
#sd-sspai .sd-refresh.sd-busy svg{animation:sd-spin .8s linear infinite}
@keyframes sd-spin{to{transform:rotate(360deg)}}
#sd-sspai .sd-toggle{height:22px;padding:0 7px;font-size:11.5px;border:1px solid var(--line)}
#sd-sspai .sd-btn:hover{background:var(--red-soft);color:var(--red)}
#sd-sspai .sd-list{flex:1 1 auto;overflow-y:auto;overflow-x:hidden;padding:2px 14px 8px;scrollbar-width:thin;scrollbar-color:rgba(128,128,128,.35) transparent}
#sd-sspai .sd-list::-webkit-scrollbar{width:5px}
#sd-sspai .sd-list::-webkit-scrollbar-thumb{background:rgba(128,128,128,.35);border-radius:3px}
#sd-sspai .sd-item{display:flex;gap:10px;align-items:flex-start;padding:10px 8px 10px 6px;margin:0 -6px;border-bottom:1px solid var(--line);border-radius:8px;cursor:pointer;transition:background .15s}
#sd-sspai .sd-item:hover{background:var(--red-soft)}
#sd-sspai .sd-rank{flex:none;width:22px;padding-top:2px;font:600 12.5px/1.4 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;color:var(--sub);opacity:.75;letter-spacing:-.3px;font-variant-numeric:tabular-nums}
#sd-sspai .sd-top .sd-rank{color:var(--red);opacity:1;font-weight:700}
#sd-sspai .sd-body{flex:1 1 auto;min-width:0}
#sd-sspai .sd-title{display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow:hidden;color:var(--fg);text-decoration:none;font-size:14px;font-weight:600;line-height:1.42;letter-spacing:.1px;overflow-wrap:anywhere;word-break:break-word;transition:color .15s}
#sd-sspai .sd-item:hover .sd-title,#sd-sspai .sd-title:hover{color:var(--red)}
#sd-sspai .sd-title:focus-visible{outline:2px solid var(--red);outline-offset:2px;border-radius:3px}
#sd-sspai .sd-meta{display:flex;flex-wrap:wrap;align-items:center;gap:3px 10px;margin-top:5px;font-size:11.5px;line-height:1.4;color:var(--meta);min-width:0}
#sd-sspai .sd-meta>span{min-width:0;max-width:100%;overflow-wrap:anywhere}
#sd-sspai .sd-author{font-weight:500;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:9em!important}
#sd-sspai .sd-time{white-space:nowrap}

#sd-sspai .sd-tag{flex:none;padding:0 5px;border-radius:4px;background:var(--badge-bg);color:var(--badge-fg);font-size:10.5px;font-weight:600;line-height:16px;letter-spacing:.2px;white-space:nowrap}
#sd-sspai .sd-tag-prime{background:var(--prime-bg);color:var(--prime-fg)}
#sd-sspai .sd-stats{display:inline-flex;align-items:center;gap:8px;white-space:nowrap;flex:none}
#sd-sspai .sd-mi{display:inline-flex;align-items:center;gap:3px;white-space:nowrap;font-variant-numeric:tabular-nums}
#sd-sspai .sd-mi svg{width:11px;height:11px;fill:none;stroke:currentColor;stroke-width:2;stroke-linejoin:round;flex:none;opacity:.85}
#sd-sspai .sd-end{padding:14px 0 6px;text-align:center;font-size:11px;color:var(--sub);letter-spacing:1px;opacity:.8}
.sd-back{position:fixed;right:10px;bottom:10px;z-index:2147483647;border:0;border-radius:999px;padding:6px 12px;background:#d7191a;color:#fff;font:600 12px/1.2 -apple-system,"PingFang SC",sans-serif;box-shadow:0 2px 10px rgba(0,0,0,.22);cursor:pointer}
@media (max-width:260px){
 #sd-sspai .sd-head{padding:10px 10px 9px;gap:7px}
 #sd-sspai .sd-list{padding:2px 10px 8px}
 #sd-sspai .sd-brand strong{font-size:16px}
 #sd-sspai .sd-item{gap:8px;padding:9px 6px 9px 4px}
 #sd-sspai .sd-rank{width:19px}
 #sd-sspai .sd-title{font-size:13.5px}
 #sd-sspai .sd-count{display:none}
 #sd-sspai .sd-meta{gap:3px 6px}
 #sd-sspai .sd-stats{gap:6px}
}
@media (prefers-color-scheme:dark){
 html.sd-sspai-on:not(.sd-sspai-original):not(.sd-sspai-away),html.sd-sspai-on:not(.sd-sspai-original):not(.sd-sspai-away) body{background:#17171a}
 #sd-sspai{--bg:#17171a;--fg:#ececee;--sub:#9a9aa2;--meta:#a0a0a8;--line:rgba(255,255,255,.08);--red:#ff5a5c;--red-soft:rgba(255,90,92,.1);--badge-bg:rgba(255,90,92,.14);--badge-fg:#ff7b7d;--prime-bg:rgba(226,184,92,.14);--prime-fg:#e2b85c;--head-bg:rgba(23,23,26,.92)}
 #sd-sspai .sd-logo{background:#d7191a;box-shadow:0 1px 2px rgba(0,0,0,.4)}
}
`;

  // ---------- 启动：等待 SPA 渲染 ----------
  let debounce = null;
  let apiStarted = false;
  function isOwnNode(node) {
    if (!node) return false;
    const elem = node.nodeType === 1 ? node : node.parentElement;
    return !!(elem && elem.closest && elem.closest('#sd-sspai, .sd-back, #sd-sspai-style'));
  }
  function isOwnMutation(m) {
    if (isOwnNode(m.target)) return true;
    if (m.type === 'childList' && (m.addedNodes.length || m.removedNodes.length)) {
      const nodes = [...m.addedNodes, ...m.removedNodes];
      if (nodes.every(isOwnNode)) return true;
    }
    return false;
  }
  const observer = new MutationObserver((records) => {
    if (records.every(isOwnMutation)) return;
    clearTimeout(debounce);
    debounce = setTimeout(tick, 180);
  });

  function syncRoute() {
    const onHome = location.pathname === '/';
    if (!state.rendered) {
      if (onHome) tick();
      return;
    }
    document.documentElement.classList.toggle('sd-sspai-away', !onHome);
    if (onHome) tick();
  }
  for (const method of ['pushState', 'replaceState']) {
    const orig = history[method];
    if (typeof orig === 'function') {
      history[method] = function (...args) {
        const ret = orig.apply(this, args);
        syncRoute();
        return ret;
      };
    }
  }
  window.addEventListener('popstate', syncRoute);

  function tick() {
    if (location.pathname !== '/') return;
    const dom = scrapeDom();
    if (dom.length) state.dom = dom;
    merge();
    if (!state.rendered) {
      // 没抓到任何有效文章时，绝不隐藏原页面
      if (state.items.length) activate();
    } else if (state.items.length) {
      renderList();
    }
    if (state.dom.length && !apiStarted) {
      apiStarted = true;
      loadApi(false).then(() => {
        merge();
        if (!state.rendered) activate();
        else if (state.items.length) renderList();
      });
    }
  }

  // 兼容 document-start：此时 <html> 可能尚未创建
  if (document.documentElement) {
    observer.observe(document.documentElement, { childList: true, subtree: true, characterData: true });
    tick();
  } else {
    document.addEventListener('readystatechange', function onReady() {
      if (!document.documentElement) return;
      document.removeEventListener('readystatechange', onReady);
      observer.observe(document.documentElement, { childList: true, subtree: true, characterData: true });
      tick();
    });
  }
  // DOM 迟迟不出现时，尝试用同源接口兜底；仍无数据则保持原页面
  setTimeout(() => {
    if (state.rendered || apiStarted) return;
    apiStarted = true;
    loadApi(false).then(() => { merge(); if (!state.rendered) activate(); });
  }, 6000);
})();
