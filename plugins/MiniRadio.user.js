// ==UserScript==
// @name 迷你收音机
// @name:en Mini Radio
// @description 把 SomaFM 变成刘海里的复古迷你收音机：50+ 零广告独立电台、随机漫游、一键切台与实时曲目复制
// @description:en Turn SomaFM into a retro mini radio in the notch: 50+ commercial-free stations, random roam, instant switching, and one-click track copy
// @version 1.0.0
// @url https://somafm.com/
// @match https://somafm.com/
// @match https://somafm.com/*
// @run-at document-end
// @grant none
// ==/UserScript==
(() => {
  'use strict';

  const ROOT_ID = 'sd-radio';
  if (document.getElementById(ROOT_ID) || window.__sdRadioPending) return;
  if (location.pathname !== '/' && location.pathname !== '') return;

  window.__sdRadioPending = true;

  const NS = 'http://www.w3.org/2000/svg';
  const STORAGE_KEY = 'sd-mini-radio-v1';

  const CATEGORIES = [
    { id: 'hot', label: '热门' },
    { id: 'ambient', label: '氛围' },
    { id: 'electronic', label: '电子' },
    { id: 'lounge', label: '爵士' },
    { id: 'rock', label: '摇滚' },
    { id: 'all', label: '全部' }
  ];

  const GENRE_ZH = {
    ambient: '氛围',
    electronic: '电子',
    lounge: '沙发',
    jazz: '爵士',
    chill: '弛放',
    alternative: '另类',
    rock: '摇滚',
    '70s': '70年代',
    oldies: '怀旧',
    bossanova: '波萨诺瓦',
    world: '世界音乐',
    eclectic: '折衷',
    americana: '美式民谣',
    folk: '民谣',
    hiphop: '嘻哈',
    holiday: '节日',
    industrial: '工业',
    metal: '金属',
    reggae: '雷鬼',
    celtic: '凯尔特',
    tiki: '提基',
    specials: '特别频道',
    live: '现场',
    spoken: '人声',
    news: '资讯'
  };

  const FALLBACK_CHANNELS = [
    {
      id: 'groovesalad',
      title: 'Groove Salad',
      description: 'A nicely chilled plate of ambient/downtempo beats and grooves.',
      genre: 'ambient|electronic',
      listeners: '1200',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/groovesalad120.png'
    },
    {
      id: 'dronezone',
      title: 'Drone Zone',
      description: 'Served best chilled, safe with most medications.',
      genre: 'ambient',
      listeners: '700',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/dronezone120.png'
    },
    {
      id: 'deepspaceone',
      title: 'Deep Space One',
      description: 'Deep ambient electronic, experimental and space music.',
      genre: 'ambient',
      listeners: '350',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/deepspaceone120.png'
    },
    {
      id: 'lush',
      title: 'Lush',
      description: 'Sensuous and mellow female vocals, many with an electronic influence.',
      genre: 'electronic',
      listeners: '220',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/lush120.png'
    },
    {
      id: 'defcon',
      title: 'DEF CON Radio',
      description: 'Music for Hacking. The DEF CON Year-Round Channel.',
      genre: 'electronic|specials',
      listeners: '180',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/defcon120.png'
    },
    {
      id: 'secretagent',
      title: 'Secret Agent',
      description: 'The soundtrack for your stylish, mysterious, dangerous life.',
      genre: 'lounge',
      listeners: '200',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/secretagent120.png'
    },
    {
      id: 'indiepop',
      title: 'Indie Pop Rocks!',
      description: 'New and classic favorite indie pop tracks.',
      genre: 'alternative|rock',
      listeners: '260',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/indiepop120.png'
    },
    {
      id: 'bossa',
      title: 'Bossa Beyond',
      description: 'Silky-smooth sounds of Brazil, bossa nova and beyond.',
      genre: 'bossanova|world',
      listeners: '90',
      lastPlaying: 'SomaFM Live Stream',
      image: 'https://api.somafm.com/logos/120/bossa120.png'
    }
  ];

  const ICON = {
    play: ['M6.8 4.4v11.2c0 .7.8 1.1 1.4.7l8.2-5.6c.5-.3.5-1.1 0-1.4L8.2 3.7c-.6-.4-1.4 0-1.4.7z'],
    pause: ['M6 4.5h2.8v11H6z', 'M11.2 4.5H14v11h-2.8z'],
    prev: ['M5.5 5v10', 'M14.5 5.3L8.2 10l6.3 4.7V5.3z'],
    next: ['M14.5 5v10', 'M5.5 5.3L11.8 10l-6.3 4.7V5.3z'],
    shuffle: ['M3 6.5h2.6c1.5 0 2.5.8 3.6 2.5l1.6 2.5c1 1.5 2 2 3.4 2H17', 'M14.6 11.2L17 13.5l-2.4 2.3', 'M3 13.5h2.6c1.2 0 2.1-.5 3-1.7', 'M11.3 8.1c.9-1.1 1.8-1.6 2.9-1.6H17', 'M14.6 4.2L17 6.5l-2.4 2.3'],
    sound: ['M3 8v4h2.8L9.5 15V5L5.8 8z', 'M12.2 7.2a4 4 0 0 1 0 5.6', 'M14.5 5a7 7 0 0 1 0 10'],
    soundLow: ['M3 8v4h2.8L9.5 15V5L5.8 8z', 'M12.2 7.5a3.5 3.5 0 0 1 0 5'],
    muted: ['M3 8v4h2.8L9.5 15V5L5.8 8z', 'M12.5 8l4 4', 'M16.5 8l-4 4'],
    copy: ['M7 7h8.5v9.5H7z', 'M4.5 12.5V4.5h8'],
    check: ['M4.5 10.5l3.5 3.5 7.5-8'],
    external: ['M11.5 4.5H15.5V8.5', 'M15.5 4.5L9.5 10.5', 'M14 11.5v3a1 1 0 0 1-1 1H5.5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h3'],
    music: ['M8 14.5a2 2 0 1 1-2-2 2 2 0 0 1 2 2z', 'M15 13a2 2 0 1 1-2-2 2 2 0 0 1 2 2z', 'M8 14.5V6.2l7-1.4V13']
  };

  function el(tag, cls, text) {
    const node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text != null) node.textContent = text;
    return node;
  }

  function svg(paths, cls, filled) {
    const s = document.createElementNS(NS, 'svg');
    s.setAttribute('viewBox', '0 0 20 20');
    s.setAttribute('aria-hidden', 'true');
    if (cls) s.setAttribute('class', cls);
    if (filled) s.setAttribute('data-fill', '1');
    for (const d of paths) {
      const p = document.createElementNS(NS, 'path');
      p.setAttribute('d', d);
      s.append(p);
    }
    return s;
  }

  function openExternal(url) {
    if (!url) return;
    try {
      if (window.SpicyDog && typeof window.SpicyDog.openInBrowser === 'function') {
        window.SpicyDog.openInBrowser(url);
        return;
      }
    } catch (_) {}
    window.open(url, '_blank', 'noopener,noreferrer');
  }

  function loadSaved() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (!raw) return {};
      const parsed = JSON.parse(raw);
      return parsed && typeof parsed === 'object' ? parsed : {};
    } catch (_) {
      return {};
    }
  }

  function saveState(patch) {
    try {
      const cur = loadSaved();
      localStorage.setItem(STORAGE_KEY, JSON.stringify(Object.assign(cur, patch)));
    } catch (_) {}
  }

  function formatGenre(raw) {
    if (!raw) return '独立电台';
    const parts = raw.split('|').map(s => s.trim().toLowerCase()).filter(Boolean);
    const mapped = parts.slice(0, 2).map(p => GENRE_ZH[p] || p);
    return mapped.join(' · ') || '独立电台';
  }

  function formatListeners(val) {
    const n = parseInt(val, 10);
    if (!Number.isFinite(n) || n <= 0) return '';
    if (n >= 1000) return (n / 1000).toFixed(1).replace(/\.0$/, '') + 'k';
    return String(n);
  }

  function matchCategory(ch, catId) {
    if (catId === 'all' || catId === 'hot') return true;
    const g = (ch.genre || '').toLowerCase();
    if (catId === 'ambient') return /ambient|chill/.test(g);
    if (catId === 'electronic') return /electronic|industrial|hiphop/.test(g);
    if (catId === 'lounge') return /lounge|jazz|bossanova|tiki|world/.test(g);
    if (catId === 'rock') return /rock|alternative|70s|metal|americana|folk|oldies/.test(g);
    return true;
  }

  function defaultStreamsFor(id) {
    return [
      'https://ice2.somafm.com/' + id + '-128-mp3',
      'https://ice4.somafm.com/' + id + '-128-mp3',
      'https://ice6.somafm.com/' + id + '-128-mp3',
      'https://ice5.somafm.com/' + id + '-128-mp3'
    ];
  }

  async function resolveStreams(id, cache) {
    if (cache.has(id)) return cache.get(id);
    const fallback = defaultStreamsFor(id);
    try {
      const res = await fetch('/' + encodeURIComponent(id) + '.pls', { cache: 'no-store' });
      if (res.ok) {
        const text = await res.text();
        const urls = [];
        for (const line of text.split(/\r?\n/)) {
          const m = line.match(/^File\d+=(https?:\/\/\S+)/i);
          if (m && m[1]) {
            const u = m[1].replace(/^http:/i, 'https:');
            if (!urls.includes(u)) urls.push(u);
          }
        }
        if (urls.length) {
          cache.set(id, urls);
          return urls;
        }
      }
    } catch (_) {}
    cache.set(id, fallback);
    return fallback;
  }

  function copyText(text) {
    if (!text) return Promise.resolve(false);
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      return navigator.clipboard.writeText(text).then(() => true).catch(() => fallbackCopy(text));
    }
    return Promise.resolve(fallbackCopy(text));
  }

  function fallbackCopy(text) {
    try {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.setAttribute('readonly', '');
      ta.style.position = 'fixed';
      ta.style.top = '0';
      ta.style.left = '-9999px';
      ta.style.opacity = '0';
      ta.style.pointerEvents = 'none';
      const host = document.getElementById(ROOT_ID) || document.body;
      host.appendChild(ta);
      ta.select();
      const ok = document.execCommand('copy');
      ta.remove();
      return !!ok;
    } catch (_) {
      return false;
    }
  }

  function mount() {
    if (document.getElementById(ROOT_ID)) {
      window.__sdRadioPending = false;
      return;
    }

    const styleEl = document.createElement('style');
    styleEl.id = 'sd-radio-style';
    styleEl.textContent = CSS;
    document.head.appendChild(styleEl);

    const saved = loadSaved();
    let channels = FALLBACK_CHANNELS.slice();
    let activeCat = 'hot';
    let currentId = typeof saved.channelId === 'string' ? saved.channelId : 'groovesalad';
    let volume = typeof saved.volume === 'number' && Number.isFinite(saved.volume)
      ? Math.max(0, Math.min(1, saved.volume))
      : 0.78;
    let muted = false;
    let playState = 'paused';
    let playToken = 0;
    const streamCache = new Map();
    let copyTimer = null;
    let currentTrackText = '';

    const audio = window.__sdRadioAudio instanceof HTMLAudioElement
      ? window.__sdRadioAudio
      : document.createElement('audio');
    audio.id = 'sd-radio-audio';
    audio.preload = 'none';
    audio.volume = volume;
    audio.muted = muted;
    window.__sdRadioAudio = audio;

    const root = el('section');
    root.id = ROOT_ID;
    root.setAttribute('aria-label', '迷你收音机');
    root.append(audio);

    // 1. Header
    const header = el('header', 'sdr-head');
    const brand = el('div', 'sdr-brand');
    const logo = el('div', 'sdr-logo');
    const eq = el('span', 'sdr-eq');
    for (let i = 0; i < 4; i++) eq.append(el('i'));
    logo.append(eq);

    const titles = el('div', 'sdr-titles');
    const titleMain = el('strong', '', '迷你收音机');
    const statusWrap = el('span', 'sdr-status');
    const statusDot = el('i', 'sdr-dot');
    const statusText = el('span', 'sdr-status-text', '已暂停');
    statusWrap.append(statusDot, statusText);
    titles.append(titleMain, statusWrap);
    brand.append(logo, titles);

    const headActions = el('div', 'sdr-head-actions');
    const randomBtn = el('button', 'sdr-pill-btn sdr-roam-btn');
    randomBtn.type = 'button';
    randomBtn.title = '随机漫游电台';
    randomBtn.setAttribute('aria-label', '随机漫游');
    randomBtn.append(svg(ICON.shuffle, 'sdr-ic-sm'), el('span', 'sdr-roam-label', '漫游'));

    const origBtn = el('button', 'sdr-pill-btn sdr-orig-btn', '原页');
    origBtn.type = 'button';
    origBtn.title = '切换到 SomaFM 原网页';
    origBtn.setAttribute('aria-pressed', 'false');

    const collapseBtn = el('button', 'sdr-collapse', '返回迷你收音机');
    collapseBtn.type = 'button';

    headActions.append(randomBtn, origBtn, collapseBtn);
    header.append(brand, headActions);

    // 2. Now Playing Dashboard Card
    const card = el('div', 'sdr-card');

    const nowTop = el('div', 'sdr-now-top');
    const coverWrap = el('div', 'sdr-cover');
    const coverImg = document.createElement('img');
    coverImg.alt = '';
    coverImg.decoding = 'async';
    const coverFallback = el('span', 'sdr-cover-fb', 'FM');
    coverWrap.append(coverImg, coverFallback);

    const meta = el('div', 'sdr-meta');
    const chNameRow = el('div', 'sdr-ch-row');
    const chName = el('div', 'sdr-ch-name', 'Groove Salad');
    const wave = el('span', 'sdr-wave');
    wave.setAttribute('aria-hidden', 'true');
    for (let i = 0; i < 5; i++) wave.append(el('i'));
    chNameRow.append(chName, wave);

    const chSub = el('div', 'sdr-ch-sub');
    const genreBadge = el('span', 'sdr-genre-tag', '氛围 · 电子');
    const listenerBadge = el('span', 'sdr-listeners', '');
    chSub.append(genreBadge, listenerBadge);

    meta.append(chNameRow, chSub);
    nowTop.append(coverWrap, meta);

    // Track copy bar
    const trackBtn = el('button', 'sdr-track');
    trackBtn.type = 'button';
    trackBtn.title = '点击复制当前曲目';
    const trackIcon = el('span', 'sdr-track-ic');
    trackIcon.append(svg(ICON.music));
    const trackTextEl = el('span', 'sdr-track-text', '正在获取曲目…');
    const copyBadge = el('span', 'sdr-copy-badge');
    const copyBadgeIcon = el('span', 'sdr-copy-ic');
    copyBadgeIcon.append(svg(ICON.copy));
    const copyBadgeTxt = el('span', 'sdr-copy-txt', '复制');
    copyBadge.append(copyBadgeIcon, copyBadgeTxt);
    trackBtn.append(trackIcon, trackTextEl, copyBadge);

    // Controls row
    const controls = el('div', 'sdr-controls');
    const transport = el('div', 'sdr-transport');

    const prevBtn = el('button', 'sdr-ctrl-btn');
    prevBtn.type = 'button';
    prevBtn.title = '上一台';
    prevBtn.setAttribute('aria-label', '上一台');
    prevBtn.append(svg(ICON.prev, '', true));

    const playBtn = el('button', 'sdr-play');
    playBtn.type = 'button';
    playBtn.title = '播放';
    playBtn.setAttribute('aria-label', '播放');
    playBtn.append(svg(ICON.play, 'sdr-play-tri', true));

    const nextBtn = el('button', 'sdr-ctrl-btn');
    nextBtn.type = 'button';
    nextBtn.title = '下一台';
    nextBtn.setAttribute('aria-label', '下一台');
    nextBtn.append(svg(ICON.next, '', true));

    transport.append(prevBtn, playBtn, nextBtn);

    const volWrap = el('div', 'sdr-vol');
    const muteBtn = el('button', 'sdr-vol-btn');
    muteBtn.type = 'button';
    muteBtn.title = '静音';
    muteBtn.setAttribute('aria-label', '静音');
    muteBtn.append(svg(ICON.sound));

    const volRange = document.createElement('input');
    volRange.type = 'range';
    volRange.className = 'sdr-range';
    volRange.min = '0';
    volRange.max = '100';
    volRange.step = '1';
    volRange.value = String(Math.round(volume * 100));
    volRange.setAttribute('aria-label', '音量');

    volWrap.append(muteBtn, volRange);
    controls.append(transport, volWrap);

    card.append(nowTop, trackBtn, controls);

    // 3. Category Pills
    const catsBar = el('div', 'sdr-cats');
    catsBar.setAttribute('role', 'tablist');
    catsBar.setAttribute('aria-label', '频道分类');
    const catBtns = [];
    for (const c of CATEGORIES) {
      const b = el('button', 'sdr-cat', c.label);
      b.type = 'button';
      b.dataset.cat = c.id;
      b.setAttribute('role', 'tab');
      b.setAttribute('aria-selected', c.id === activeCat ? 'true' : 'false');
      if (c.id === activeCat) b.classList.add('is-on');
      b.addEventListener('click', () => {
        activeCat = c.id;
        for (const btn of catBtns) {
          const on = btn.dataset.cat === activeCat;
          btn.classList.toggle('is-on', on);
          btn.setAttribute('aria-selected', on ? 'true' : 'false');
        }
        renderList();
      });
      catBtns.push(b);
      catsBar.append(b);
    }

    // 4. Channel List
    const listWrap = el('div', 'sdr-list');
    listWrap.setAttribute('role', 'listbox');
    listWrap.setAttribute('aria-label', '电台列表');

    // 5. Footer
    const foot = el('footer', 'sdr-foot');
    const footLeft = el('span', 'sdr-foot-hint', 'SomaFM · 零广告独立电台');
    const footLink = el('button', 'sdr-foot-link');
    footLink.type = 'button';
    footLink.title = '在浏览器打开当前频道页';
    footLink.append(el('span', '', '频道页'), svg(ICON.external, 'sdr-ic-xs'));
    footLink.addEventListener('click', () => {
      const ch = getCurrentChannel();
      openExternal(ch ? 'https://somafm.com/' + ch.id + '/' : 'https://somafm.com/');
    });
    foot.append(footLeft, footLink);

    root.append(header, card, catsBar, listWrap, foot);
    document.body.prepend(root);

    function getFilteredChannels() {
      const filtered = channels.filter(ch => matchCategory(ch, activeCat));
      const sorted = filtered.slice().sort((a, b) => (parseInt(b.listeners, 10) || 0) - (parseInt(a.listeners, 10) || 0));
      return activeCat === 'hot' ? sorted.slice(0, 18) : sorted;
    }

    function getCurrentChannel() {
      return channels.find(c => c.id === currentId) || channels[0] || FALLBACK_CHANNELS[0];
    }

    function paintVolume() {
      const pct = muted ? 0 : Math.round(volume * 100);
      volRange.value = String(pct);
      volRange.style.setProperty('--p', pct + '%');
      const iconPaths = (muted || volume <= 0.001) ? ICON.muted : volume < 0.45 ? ICON.soundLow : ICON.sound;
      muteBtn.replaceChildren(svg(iconPaths));
      muteBtn.classList.toggle('is-muted', muted || volume <= 0.001);
      muteBtn.title = muted ? '取消静音' : '静音';
      muteBtn.setAttribute('aria-label', muted ? '取消静音' : '静音');
    }

    let lastPlayVisual = null;
    function paintPlayState() {
      const isPlaying = playState === 'playing';
      const isLoading = playState === 'loading';
      const isError = playState === 'error';

      root.classList.toggle('is-playing', isPlaying);
      root.classList.toggle('is-loading', isLoading);
      root.classList.toggle('is-muted', muted || volume <= 0.001);

      const showPause = isPlaying || isLoading;
      if (lastPlayVisual !== showPause) {
        playBtn.replaceChildren(showPause ? svg(ICON.pause, '', true) : svg(ICON.play, 'sdr-play-tri', true));
        lastPlayVisual = showPause;
      }
      playBtn.title = showPause ? '暂停' : '播放';
      playBtn.setAttribute('aria-label', showPause ? '暂停' : '播放');

      if (isError) {
        statusText.textContent = '连接失败 · 点播放重试';
      } else if (isLoading) {
        statusText.textContent = '正在调频…';
      } else if (isPlaying && (muted || volume <= 0.001)) {
        statusText.textContent = '已静音';
      } else if (isPlaying) {
        statusText.textContent = '收听中 · LIVE';
      } else {
        statusText.textContent = '已暂停';
      }

      const rows = listWrap.querySelectorAll('.sdr-row');
      for (const row of rows) {
        row.classList.toggle('is-playing', row.dataset.id === currentId && isPlaying);
      }
    }

    function paintCurrentChannel() {
      const ch = getCurrentChannel();
      if (!ch) return;
      chName.textContent = ch.title;
      genreBadge.textContent = formatGenre(ch.genre);
      const l = formatListeners(ch.listeners);
      listenerBadge.textContent = l ? l + ' 人在线' : '';
      listenerBadge.style.display = l ? '' : 'none';

      const initials = (ch.title || 'FM').replace(/[^A-Za-z0-9]/g, '').slice(0, 2).toUpperCase() || 'FM';
      coverFallback.textContent = initials;
      if (ch.image) {
        coverImg.onload = () => { coverWrap.classList.add('has-img'); };
        coverImg.onerror = () => { coverWrap.classList.remove('has-img'); };
        if (coverImg.src !== ch.image) {
          coverWrap.classList.remove('has-img');
          coverImg.src = ch.image;
        } else if (coverImg.complete && coverImg.naturalWidth > 0) {
          coverWrap.classList.add('has-img');
        }
      } else {
        coverWrap.classList.remove('has-img');
        coverImg.removeAttribute('src');
      }

      setTrackDisplay(ch.lastPlaying || ch.description || ch.title);

      const activeId = channels.some(c => c.id === currentId) ? currentId : ch.id;
      const rows = listWrap.querySelectorAll('.sdr-row');
      for (const row of rows) {
        const active = row.dataset.id === activeId;
        row.classList.toggle('is-active', active);
        row.classList.toggle('is-playing', active && playState === 'playing');
        row.setAttribute('aria-selected', active ? 'true' : 'false');
      }
    }

    function setTrackDisplay(text) {
      const clean = String(text || '').replace(/\s+/g, ' ').trim();
      currentTrackText = clean;
      trackTextEl.textContent = clean || 'SomaFM Live';
    }

    function renderList() {
      const items = getFilteredChannels();
      const frag = document.createDocumentFragment();
      for (const ch of items) {
        const row = el('button', 'sdr-row');
        row.type = 'button';
        row.dataset.id = ch.id;
        row.setAttribute('role', 'option');
        const active = ch.id === currentId;
        row.classList.toggle('is-active', active);
        row.classList.toggle('is-playing', active && playState === 'playing');
        row.setAttribute('aria-selected', active ? 'true' : 'false');

        const thumb = el('span', 'sdr-row-thumb');
        const fb = el('span', 'sdr-row-fb', (ch.title || 'FM').slice(0, 2).toUpperCase());
        thumb.append(fb);
        if (ch.image) {
          const img = document.createElement('img');
          img.alt = '';
          img.loading = 'lazy';
          img.decoding = 'async';
          img.onload = () => thumb.classList.add('has-img');
          img.onerror = () => thumb.classList.remove('has-img');
          img.src = ch.image;
          thumb.append(img);
        }

        const info = el('span', 'sdr-row-info');
        const nameEl = el('span', 'sdr-row-name', ch.title);
        const subText = formatGenre(ch.genre) + (ch.lastPlaying ? ' · ' + ch.lastPlaying : '');
        const subEl = el('span', 'sdr-row-sub', subText);
        info.append(nameEl, subEl);

        const right = el('span', 'sdr-row-right');
        const miniEq = el('span', 'sdr-mini-eq');
        for (let i = 0; i < 3; i++) miniEq.append(el('i'));
        const countEl = el('span', 'sdr-row-cnt', formatListeners(ch.listeners));
        right.append(miniEq, countEl);

        row.append(thumb, info, right);
        row.addEventListener('click', () => {
          if (ch.id === currentId && (playState === 'playing' || playState === 'loading')) {
            stopAudio();
          } else {
            selectChannel(ch.id, true);
          }
        });
        frag.append(row);
      }
      listWrap.replaceChildren(frag);
    }

    let activeStream = null;
    let probingToken = 0;

    function stopAudio() {
      playToken++;
      activeStream = null;
      probingToken = 0;
      try {
        audio.pause();
        audio.removeAttribute('src');
        audio.load();
      } catch (_) {}
      playState = 'paused';
      paintPlayState();
    }

    async function tryFromIndex(id, urls, startIdx, token) {
      for (let i = startIdx; i < urls.length; i++) {
        if (token !== playToken) return false;
        probingToken = token;
        const ok = await tryPlayUrl(urls[i], token);
        if (probingToken === token) probingToken = 0;
        if (ok) {
          if (token === playToken) {
            activeStream = { token, id, urls, index: i };
            playState = 'playing';
            paintPlayState();
          }
          return true;
        }
      }
      if (token === playToken) {
        activeStream = null;
        playState = 'error';
        paintPlayState();
      }
      return false;
    }

    async function startStream(id) {
      const token = ++playToken;
      activeStream = null;
      probingToken = token;
      try {
        audio.pause();
        audio.removeAttribute('src');
        audio.load();
      } catch (_) {}

      playState = 'loading';
      paintPlayState();

      const urls = await resolveStreams(id, streamCache);
      if (token !== playToken) return;

      await tryFromIndex(id, urls, 0, token);
    }

    function tryPlayUrl(url, token) {
      return new Promise(resolve => {
        if (token !== playToken) { resolve(false); return; }
        let settled = false;
        const done = (val) => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          audio.removeEventListener('playing', onPlaying);
          audio.removeEventListener('canplay', onCanPlay);
          audio.removeEventListener('error', onError);
          resolve(val);
        };
        const onPlaying = () => done(true);
        const onCanPlay = () => { if (!audio.paused) done(true); };
        const onError = () => done(false);
        const timer = setTimeout(() => { done(!audio.paused && audio.readyState >= 2); }, 7000);

        audio.addEventListener('playing', onPlaying, { once: true });
        audio.addEventListener('canplay', onCanPlay, { once: true });
        audio.addEventListener('error', onError, { once: true });

        try {
          audio.volume = volume;
          audio.muted = muted;
          audio.src = url;
          audio.load();
          const p = audio.play();
          if (p && typeof p.then === 'function') {
            p.then(() => {
              if (token !== playToken) {
                try { audio.pause(); } catch (_) {}
                done(false);
              } else if (audio.readyState >= 2) {
                done(true);
              }
            }).catch(() => done(false));
          }
        } catch (_) {
          done(false);
        }
      });
    }

    audio.addEventListener('playing', () => {
      if (playState !== 'paused') {
        playState = 'playing';
        paintPlayState();
      }
    });
    audio.addEventListener('waiting', () => {
      if (playState === 'playing') {
        playState = 'loading';
        paintPlayState();
      }
    });
    audio.addEventListener('pause', () => {
      if (!audio.src || playState === 'playing') {
        playState = 'paused';
        paintPlayState();
      }
    });
    audio.addEventListener('error', () => {
      if (!activeStream || activeStream.token !== playToken) return;
      if (probingToken === playToken) return;
      if (playState !== 'playing' && playState !== 'loading') return;
      const { token, id, urls, index } = activeStream;
      activeStream = null;
      const nextIdx = index + 1;
      if (nextIdx < urls.length) {
        playState = 'loading';
        paintPlayState();
        tryFromIndex(id, urls, nextIdx, token);
      } else {
        playState = 'error';
        paintPlayState();
      }
    });

    function selectChannel(id, autoPlay) {
      const target = channels.find(c => c.id === id);
      if (!target) return;
      currentId = target.id;
      saveState({ channelId: currentId });
      paintCurrentChannel();
      fetchCurrentSong(currentId);
      for (const row of listWrap.children) {
        if (row.dataset && row.dataset.id === currentId) {
          row.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
          break;
        }
      }
      if (autoPlay) startStream(currentId);
    }

    function stepChannel(delta) {
      const pool = getFilteredChannels();
      const list = pool.length ? pool : channels;
      if (!list.length) return;
      const idx = list.findIndex(c => c.id === currentId);
      const nextIdx = idx < 0 ? 0 : (idx + delta + list.length) % list.length;
      selectChannel(list[nextIdx].id, true);
    }

    function randomRoam() {
      const pool = channels.filter(c => c.id !== currentId);
      if (!pool.length) return;
      const pick = pool[Math.floor(Math.random() * pool.length)];
      randomBtn.classList.remove('is-spin');
      void randomBtn.offsetWidth;
      randomBtn.classList.add('is-spin');
      if (!getFilteredChannels().some(c => c.id === pick.id)) {
        activeCat = 'all';
        for (const btn of catBtns) {
          const on = btn.dataset.cat === 'all';
          btn.classList.toggle('is-on', on);
          btn.setAttribute('aria-selected', on ? 'true' : 'false');
        }
        renderList();
      }
      selectChannel(pick.id, true);
    }

    playBtn.addEventListener('click', () => {
      if (playState === 'playing' || playState === 'loading') {
        stopAudio();
      } else {
        startStream(currentId);
      }
    });

    prevBtn.addEventListener('click', () => stepChannel(-1));
    nextBtn.addEventListener('click', () => stepChannel(1));
    randomBtn.addEventListener('click', randomRoam);

    muteBtn.addEventListener('click', () => {
      if (muted || volume <= 0.001) {
        muted = false;
        if (volume <= 0.001) volume = 0.6;
      } else {
        muted = true;
      }
      audio.muted = muted;
      audio.volume = volume;
      saveState({ volume });
      paintVolume();
      paintPlayState();
    });

    volRange.addEventListener('input', () => {
      const v = Math.max(0, Math.min(1, (parseFloat(volRange.value) || 0) / 100));
      volume = v;
      muted = v <= 0.001;
      audio.volume = volume;
      audio.muted = muted;
      saveState({ volume });
      paintVolume();
      paintPlayState();
    });

    trackBtn.addEventListener('click', async () => {
      if (!currentTrackText) return;
      const ok = await copyText(currentTrackText);
      if (!ok) return;
      trackBtn.classList.add('is-copied');
      copyBadgeIcon.replaceChildren(svg(ICON.check));
      copyBadgeTxt.textContent = '已复制';
      clearTimeout(copyTimer);
      copyTimer = setTimeout(() => {
        trackBtn.classList.remove('is-copied');
        copyBadgeIcon.replaceChildren(svg(ICON.copy));
        copyBadgeTxt.textContent = '复制';
      }, 1600);
    });

    function setOriginalMode(on) {
      document.body.classList.toggle('sd-radio-original', on);
      origBtn.setAttribute('aria-pressed', on ? 'true' : 'false');
    }
    origBtn.addEventListener('click', () => setOriginalMode(!document.body.classList.contains('sd-radio-original')));
    collapseBtn.addEventListener('click', () => setOriginalMode(false));

    let channelsReqSeq = 0;
    async function fetchChannels() {
      const reqSeq = ++channelsReqSeq;
      try {
        const res = await fetch('/channels.json', { cache: 'no-store' });
        if (!res.ok) return;
        const json = await res.json();
        if (reqSeq !== channelsReqSeq) return;
        if (!json || !Array.isArray(json.channels) || !json.channels.length) return;
        const nextChannels = json.channels.map(c => ({
          id: String(c.id || ''),
          title: String(c.title || c.id || ''),
          description: String(c.description || ''),
          genre: String(c.genre || ''),
          listeners: String(c.listeners || '0'),
          lastPlaying: String(c.lastPlaying || ''),
          image: String(c.image || c.largeimage || '')
        })).filter(c => c.id);
        if (!nextChannels.length) return;

        const prevChannel = channels.find(c => c.id === currentId) || null;
        const hasCurrent = nextChannels.some(c => c.id === currentId);
        const playbackActive = playState === 'playing'
          || playState === 'loading'
          || !!(activeStream && activeStream.token === playToken)
          || (probingToken > 0 && probingToken === playToken)
          || (!audio.paused && !!audio.src);

        let fellBack = false;
        if (!hasCurrent) {
          if (playbackActive && prevChannel) {
            nextChannels.push(prevChannel);
          } else {
            fellBack = true;
          }
        }

        channels = nextChannels;

        if (fellBack) {
          const fallbackId = channels[0].id;
          if (playbackActive) {
            renderList();
            selectChannel(fallbackId, true);
          } else {
            stopAudio();
            currentId = fallbackId;
            saveState({ channelId: currentId });
            paintCurrentChannel();
            renderList();
            fetchCurrentSong(currentId);
          }
          return;
        }

        paintCurrentChannel();
        renderList();
      } catch (_) {}
    }

    async function fetchCurrentSong(id) {
      if (!id) return;
      try {
        const res = await fetch('/songs/' + encodeURIComponent(id) + '.json', { cache: 'no-store' });
        if (!res.ok) return;
        const json = await res.json();
        const latest = json && Array.isArray(json.songs) ? json.songs[0] : null;
        if (!latest || id !== currentId) return;
        const artist = (latest.artist || '').trim();
        const title = (latest.title || '').trim();
        const line = artist && title ? artist + ' - ' + title : (title || artist);
        if (line) {
          const ch = channels.find(c => c.id === id);
          if (ch) ch.lastPlaying = line;
          setTrackDisplay(line);
        }
      } catch (_) {}
    }

    paintVolume();
    paintCurrentChannel();
    paintPlayState();
    renderList();

    document.documentElement.setAttribute('data-spicydog-ready', 'true');
    window.__sdRadioPending = false;

    fetchChannels().then(() => fetchCurrentSong(currentId));

    setInterval(() => {
      if (!document.hidden) fetchCurrentSong(currentId);
    }, 25000);
    setInterval(() => {
      if (!document.hidden) fetchChannels();
    }, 90000);
    document.addEventListener('visibilitychange', () => {
      if (!document.hidden) fetchCurrentSong(currentId);
    });
  }

  const CSS = [
    'body:has(> #sd-radio):not(.sd-radio-original){margin:0!important;padding:0!important;overflow:hidden!important;background:transparent!important}',
    'body:has(> #sd-radio):not(.sd-radio-original)>:not(#sd-radio){display:none!important}',
    'body.sd-radio-original:has(> #sd-radio){padding-top:44px!important}',

    '#sd-radio{',
    '  --bg:#f5f2ed;--card:rgba(255,255,255,.86);--card-soft:rgba(248,244,238,.88);--line:rgba(45,35,25,.09);',
    '  --text:#1d1b18;--sub:#6c665d;--muted:#9c958a;--accent:#e55a24;--accent2:#ff8248;--accent-soft:rgba(229,90,36,.12);',
    '  --track-bg:rgba(45,35,25,.12);--shadow:0 1px 2px rgba(30,20,10,.05),0 8px 20px rgba(30,20,10,.06);',
    '  position:relative;box-sizing:border-box;width:100%;height:100vh;height:100dvh;display:flex;flex-direction:column;overflow:hidden;',
    '  font:13px/1.3 -apple-system,BlinkMacSystemFont,"SF Pro Text","PingFang SC","Helvetica Neue",sans-serif;',
    '  color:var(--text);-webkit-font-smoothing:antialiased;text-rendering:optimizeLegibility;',
    '  background:radial-gradient(115% 65% at 0% 0%,rgba(255,138,76,.22),transparent 58%),radial-gradient(90% 55% at 100% 0%,rgba(255,194,102,.18),transparent 55%),var(--bg);',
    '}',
    '#sd-radio *,#sd-radio *::before,#sd-radio *::after{box-sizing:border-box}',
    'body.sd-radio-original>#sd-radio{position:fixed;top:0;left:0;right:0;height:44px;z-index:2147483647;border-bottom:1px solid var(--line);box-shadow:0 4px 16px rgba(0,0,0,.09)}',
    'body.sd-radio-original>#sd-radio>:not(.sdr-head){display:none!important}',
    '#sd-radio button{font:inherit;color:inherit;border:0;padding:0;margin:0;background:transparent;cursor:pointer;-webkit-tap-highlight-color:transparent}',
    '#sd-radio button:focus-visible,#sd-radio input:focus-visible{outline:2px solid var(--accent);outline-offset:2px}',
    '#sd-radio svg{display:block;width:100%;height:100%;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}',
    '#sd-radio svg[data-fill="1"]{fill:currentColor;stroke:none}',

    '.sdr-head{flex:none;display:flex;align-items:center;gap:6px;padding:9px 11px 7px}',
    '.sdr-brand{display:flex;align-items:center;gap:8px;min-width:0;flex:1}',
    '.sdr-logo{flex:none;width:30px;height:30px;border-radius:9px;display:grid;place-items:center;color:#fff;background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 3px 9px rgba(229,90,36,.34),inset 0 1px 0 rgba(255,255,255,.32)}',
    '.sdr-eq{display:flex;align-items:flex-end;gap:2px;height:14px}',
    '.sdr-eq i{display:block;width:2.5px;border-radius:2px;background:#fff;transition:height .25s}',
    '.sdr-eq i:nth-child(1){height:5px}.sdr-eq i:nth-child(2){height:12px}.sdr-eq i:nth-child(3){height:8px}.sdr-eq i:nth-child(4){height:4px}',
    '.is-playing .sdr-eq i{animation:sdr-eq 1.05s ease-in-out infinite}',
    '.is-playing .sdr-eq i:nth-child(2){animation-delay:-.28s}.is-playing .sdr-eq i:nth-child(3){animation-delay:-.56s}.is-playing .sdr-eq i:nth-child(4){animation-delay:-.84s}',
    '.is-playing.is-muted .sdr-eq i{animation-play-state:paused}',
    '@keyframes sdr-eq{0%,100%{height:4px}50%{height:14px}}',

    '.sdr-titles{display:flex;flex-direction:column;min-width:0;gap:1px}',
    '.sdr-titles strong{font-size:13.5px;font-weight:650;letter-spacing:.1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.sdr-status{display:flex;align-items:center;gap:4px;font-size:10.5px;color:var(--sub);white-space:nowrap;overflow:hidden}',
    '.sdr-status-text{overflow:hidden;text-overflow:ellipsis}',
    '.sdr-dot{flex:none;width:6px;height:6px;border-radius:50%;background:var(--muted);transition:background .2s}',
    '.is-playing .sdr-dot{background:#28c840;box-shadow:0 0 0 0 rgba(40,200,64,.55);animation:sdr-breathe 1.9s ease-out infinite}',
    '.is-loading .sdr-dot{background:#ff9f0a;animation:sdr-pulse .9s ease-in-out infinite}',
    '.is-playing.is-muted .sdr-dot{background:#ff9f0a;animation:none}',
    '@keyframes sdr-breathe{0%{box-shadow:0 0 0 0 rgba(40,200,64,.55)}70%{box-shadow:0 0 0 5px rgba(40,200,64,0)}100%{box-shadow:0 0 0 0 rgba(40,200,64,0)}}',
    '@keyframes sdr-pulse{0%,100%{opacity:1}50%{opacity:.35}}',

    '.sdr-head-actions{flex:none;display:flex;align-items:center;gap:5px}',
    '#sd-radio .sdr-pill-btn{display:inline-flex;align-items:center;justify-content:center;gap:3px;height:25px;padding:0 8px;border-radius:12.5px;font-size:11px;font-weight:580;color:var(--text);background:var(--card);border:1px solid var(--line)!important;box-shadow:0 1px 2px rgba(20,15,10,.04);transition:background .15s,color .15s,transform .1s,border-color .15s;white-space:nowrap}',
    '#sd-radio .sdr-pill-btn:hover{background:var(--accent-soft);color:var(--accent);border-color:rgba(229,90,36,.25)!important}',
    '#sd-radio .sdr-pill-btn:active{transform:scale(.95)}',
    '#sd-radio svg.sdr-ic-sm{width:13px;height:13px;flex:none}',
    '.sdr-roam-btn.is-spin .sdr-ic-sm{animation:sdr-spin .45s ease}',
    '@keyframes sdr-spin{0%{transform:rotate(0)}100%{transform:rotate(360deg)}}',
    '#sd-radio .sdr-collapse{display:none;height:26px;padding:0 11px;border-radius:13px;font-size:11.5px;font-weight:600;color:#fff;background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 2px 8px rgba(229,90,36,.32)}',
    'body.sd-radio-original #sd-radio .sdr-collapse{display:inline-flex;align-items:center}',
    'body.sd-radio-original #sd-radio .sdr-pill-btn{display:none}',

    '.sdr-card{flex:none;margin:0 10px 7px;padding:9px 10px 8px;border-radius:15px;background:var(--card);border:1px solid var(--line);box-shadow:var(--shadow);-webkit-backdrop-filter:blur(18px) saturate(1.4);backdrop-filter:blur(18px) saturate(1.4);display:flex;flex-direction:column;gap:7px}',
    '.sdr-now-top{display:flex;align-items:center;gap:9px;min-width:0}',
    '.sdr-cover{position:relative;flex:none;width:44px;height:44px;border-radius:10px;overflow:hidden;background:linear-gradient(145deg,#332a24,#1f1a17);display:grid;place-items:center;box-shadow:0 3px 10px rgba(20,12,6,.18),inset 0 0 0 1px rgba(255,255,255,.15);transition:transform .2s,box-shadow .25s}',
    '.is-playing .sdr-cover{box-shadow:0 4px 14px rgba(229,90,36,.32),0 0 0 1.5px rgba(229,90,36,.48)}',
    '.sdr-cover img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;opacity:0;transition:opacity .25s}',
    '.sdr-cover.has-img img{opacity:1}',
    '.sdr-cover-fb{font-size:13px;font-weight:700;color:rgba(255,255,255,.88);letter-spacing:.5px}',

    '.sdr-meta{flex:1;min-width:0;display:flex;flex-direction:column;gap:3px}',
    '.sdr-ch-row{display:flex;align-items:center;justify-content:space-between;gap:6px;min-width:0}',
    '.sdr-ch-name{font-size:14px;font-weight:700;letter-spacing:-.1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',

    '.sdr-wave{flex:none;display:flex;align-items:center;gap:2px;height:14px}',
    '.sdr-wave i{display:block;width:2px;border-radius:1.5px;background:var(--muted);opacity:.45;height:4px;transition:background .2s,opacity .2s}',
    '.sdr-wave i:nth-child(2){height:8px}.sdr-wave i:nth-child(3){height:11px}.sdr-wave i:nth-child(4){height:7px}.sdr-wave i:nth-child(5){height:5px}',
    '.is-playing .sdr-wave i{background:var(--accent);opacity:1;animation:sdr-wave 1.15s ease-in-out infinite}',
    '.is-playing .sdr-wave i:nth-child(2){animation-delay:-.2s}.is-playing .sdr-wave i:nth-child(3){animation-delay:-.45s}.is-playing .sdr-wave i:nth-child(4){animation-delay:-.7s}.is-playing .sdr-wave i:nth-child(5){animation-delay:-.95s}',
    '.is-playing.is-muted .sdr-wave i{animation-play-state:paused;opacity:.5}',
    '@keyframes sdr-wave{0%,100%{height:3px}50%{height:14px}}',

    '.sdr-ch-sub{display:flex;align-items:center;gap:5px;min-width:0;font-size:11px;color:var(--sub)}',
    '.sdr-genre-tag{display:inline-block;max-width:100%;padding:1px 6px;border-radius:6px;font-size:10.5px;font-weight:560;color:var(--accent);background:var(--accent-soft);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.sdr-listeners{flex:none;font-size:10.5px;color:var(--muted);font-variant-numeric:tabular-nums;white-space:nowrap}',

    '#sd-radio .sdr-track{display:flex;align-items:center;gap:5px;width:100%;min-width:0;height:26px;padding:0 7px;border-radius:8px;background:var(--card-soft);border:1px solid var(--line)!important;text-align:left;transition:background .15s,border-color .15s}',
    '#sd-radio .sdr-track:hover{background:var(--accent-soft);border-color:rgba(229,90,36,.26)!important}',
    '.sdr-track-ic{flex:none;width:13px;height:13px;color:var(--accent)}',
    '.sdr-track-text{flex:1;min-width:0;font-size:11.5px;font-weight:520;color:var(--text);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.sdr-copy-badge{flex:none;display:inline-flex;align-items:center;gap:2.5px;font-size:10px;font-weight:600;color:var(--sub);padding:1px 5px;border-radius:5px;background:rgba(120,110,100,.10);transition:background .15s,color .15s;white-space:nowrap}',
    '.sdr-copy-ic{width:11px;height:11px;flex:none}',
    '#sd-radio .sdr-track.is-copied .sdr-copy-badge{background:#28c840;color:#fff}',

    '.sdr-controls{display:flex;align-items:center;justify-content:space-between;gap:8px;padding-top:1px}',
    '.sdr-transport{flex:none;display:flex;align-items:center;gap:5px}',
    '#sd-radio .sdr-ctrl-btn{width:27px;height:27px;border-radius:50%;display:grid;place-items:center;color:var(--sub);background:rgba(120,110,100,.08);transition:background .15s,color .15s,transform .1s}',
    '.sdr-ctrl-btn svg{width:14px;height:14px}',
    '#sd-radio .sdr-ctrl-btn:hover{background:var(--accent-soft);color:var(--accent)}',
    '#sd-radio .sdr-ctrl-btn:active{transform:scale(.92)}',
    '#sd-radio .sdr-play{position:relative;width:35px;height:35px;border-radius:50%;display:grid;place-items:center;color:#fff!important;background:linear-gradient(145deg,var(--accent2),var(--accent));box-shadow:0 3px 11px rgba(229,90,36,.38),inset 0 1px 0 rgba(255,255,255,.32);transition:transform .12s,box-shadow .2s}',
    '.sdr-play svg{width:16px;height:16px}',
    '.sdr-play svg.sdr-play-tri{transform:translateX(1px)}',
    '#sd-radio .sdr-play:hover{transform:scale(1.05)}',
    '#sd-radio .sdr-play:active{transform:scale(.94)}',
    '.is-playing .sdr-play::after{content:"";position:absolute;inset:-3px;border-radius:50%;border:2px solid rgba(229,90,36,.44);animation:sdr-ring 2.2s ease-out infinite}',
    '@keyframes sdr-ring{0%{transform:scale(.92);opacity:.9}100%{transform:scale(1.22);opacity:0}}',

    '.sdr-vol{flex:1;min-width:0;display:flex;align-items:center;gap:5px;justify-content:flex-end}',
    '#sd-radio .sdr-vol-btn{flex:none;width:24px;height:24px;border-radius:50%;display:grid;place-items:center;color:var(--sub);transition:background .15s,color .15s}',
    '.sdr-vol-btn svg{width:15px;height:15px}',
    '#sd-radio .sdr-vol-btn:hover{background:var(--accent-soft);color:var(--accent)}',
    '#sd-radio .sdr-vol-btn.is-muted{color:#ff9f0a;background:rgba(255,159,10,.14)}',

    '.sdr-range{-webkit-appearance:none;appearance:none;flex:1;min-width:42px;max-width:96px;height:22px;margin:0;padding:0;background:transparent;cursor:pointer;--p:78%}',
    '.sdr-range::-webkit-slider-runnable-track{height:4.5px;border-radius:3px;background:linear-gradient(90deg,var(--accent2),var(--accent)) 0/var(--p) 100% no-repeat,var(--track-bg)}',
    '.sdr-range::-webkit-slider-thumb{-webkit-appearance:none;appearance:none;width:13px;height:13px;margin-top:-4.25px;border-radius:50%;background:#fff;border:.5px solid rgba(0,0,0,.08);box-shadow:0 1px 3px rgba(0,0,0,.24);transition:transform .12s}',
    '.sdr-range:hover::-webkit-slider-thumb{transform:scale(1.12)}',
    '.sdr-range::-moz-range-track{height:4.5px;border-radius:3px;background:var(--track-bg)}',
    '.sdr-range::-moz-range-progress{height:4.5px;border-radius:3px;background:var(--accent)}',
    '.sdr-range::-moz-range-thumb{width:13px;height:13px;border-radius:50%;background:#fff;border:.5px solid rgba(0,0,0,.08);box-shadow:0 1px 3px rgba(0,0,0,.24)}',

    '.sdr-cats{flex:none;display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:4px;padding:0 10px 6px}',
    '#sd-radio .sdr-cat{min-width:0;height:22px;padding:0 2px;border-radius:11px;font-size:11px;font-weight:560;color:var(--sub);background:var(--card);border:1px solid var(--line)!important;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;transition:background .15s,color .15s,border-color .15s,transform .1s}',
    '#sd-radio .sdr-cat:hover{background:var(--accent-soft);color:var(--accent)}',
    '#sd-radio .sdr-cat:active{transform:scale(.95)}',
    '#sd-radio .sdr-cat.is-on{color:#fff;background:linear-gradient(145deg,var(--accent2),var(--accent));border-color:transparent!important;box-shadow:0 2px 6px rgba(229,90,36,.28)}',

    '.sdr-list{flex:1;min-height:0;overflow-y:auto;overflow-x:hidden;margin:0 10px;padding:4px;border-radius:14px;background:var(--card);border:1px solid var(--line);box-shadow:var(--shadow);-webkit-backdrop-filter:blur(18px) saturate(1.4);backdrop-filter:blur(18px) saturate(1.4);display:flex;flex-direction:column;gap:2px;scrollbar-width:thin;scrollbar-color:rgba(130,120,110,.32) transparent}',
    '.sdr-list::-webkit-scrollbar{width:4px}',
    '.sdr-list::-webkit-scrollbar-thumb{background:rgba(130,120,110,.32);border-radius:2px}',

    '#sd-radio .sdr-row{flex:none;display:flex;align-items:center;gap:8px;width:100%;min-width:0;padding:5px 6px;border-radius:9px;text-align:left;transition:background .15s}',
    '#sd-radio .sdr-row:hover{background:rgba(120,110,100,.08)}',
    '#sd-radio .sdr-row.is-active{background:var(--accent-soft)}',
    '.sdr-row-thumb{position:relative;flex:none;width:26px;height:26px;border-radius:7px;overflow:hidden;background:linear-gradient(145deg,#3a322c,#26201c);display:grid;place-items:center;box-shadow:0 1px 3px rgba(0,0,0,.14)}',
    '.sdr-row-thumb img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;opacity:0;transition:opacity .2s}',
    '.sdr-row-thumb.has-img img{opacity:1}',
    '.sdr-row-fb{font-size:9px;font-weight:700;color:rgba(255,255,255,.85)}',
    '.sdr-row-info{flex:1;min-width:0;display:flex;flex-direction:column;gap:1px}',
    '.sdr-row-name{font-size:12px;font-weight:600;color:var(--text);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.sdr-row.is-active .sdr-row-name{color:var(--accent)}',
    '.sdr-row-sub{font-size:10.5px;color:var(--sub);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.sdr-row-right{flex:none;display:flex;align-items:center;justify-content:flex-end;min-width:26px}',
    '.sdr-row-cnt{font-size:10.5px;color:var(--muted);font-variant-numeric:tabular-nums}',
    '.sdr-mini-eq{display:none;align-items:flex-end;gap:1.5px;height:11px}',
    '.sdr-mini-eq i{display:block;width:2px;border-radius:1.5px;background:var(--accent);height:4px}',
    '.sdr-row.is-playing .sdr-row-cnt{display:none}',
    '.sdr-row.is-playing .sdr-mini-eq{display:flex}',
    '.sdr-row.is-playing .sdr-mini-eq i{animation:sdr-mini-eq .95s ease-in-out infinite}',
    '.sdr-row.is-playing .sdr-mini-eq i:nth-child(2){animation-delay:-.3s}.sdr-row.is-playing .sdr-mini-eq i:nth-child(3){animation-delay:-.6s}',
    '@keyframes sdr-mini-eq{0%,100%{height:3px}50%{height:11px}}',

    '.sdr-foot{flex:none;display:flex;align-items:center;justify-content:space-between;padding:5px 13px 6px}',
    '.sdr-foot-hint{font-size:10px;color:var(--muted);letter-spacing:.15px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '#sd-radio .sdr-foot-link{flex:none;display:inline-flex;align-items:center;gap:3px;font-size:10.5px;color:var(--sub);transition:color .15s;white-space:nowrap}',
    '#sd-radio .sdr-foot-link:hover{color:var(--accent)}',
    '#sd-radio svg.sdr-ic-xs{width:11px;height:11px;flex:none}',

    '@media (max-width:260px){',
    '  .sdr-head{padding:8px 8px 6px;gap:4px}',
    '  .sdr-logo{width:26px;height:26px;border-radius:8px}',
    '  .sdr-titles strong{font-size:12.5px}',
    '  .sdr-status{font-size:10px}',
    '  #sd-radio .sdr-pill-btn{height:23px;padding:0 6px;font-size:10.5px}',
    '  .sdr-roam-label{display:none}',
    '  .sdr-card{margin:0 7px 6px;padding:8px 8px 7px;gap:6px;border-radius:13px}',
    '  .sdr-cover{width:38px;height:38px;border-radius:9px}',
    '  .sdr-ch-name{font-size:13px}',
    '  .sdr-listeners{display:none}',
    '  .sdr-copy-txt{display:none}',
    '  .sdr-controls{gap:5px}',
    '  .sdr-transport{gap:3px}',
    '  #sd-radio .sdr-ctrl-btn{width:24px;height:24px}',
    '  #sd-radio .sdr-play{width:32px;height:32px}',
    '  .sdr-range{min-width:34px;max-width:72px}',
    '  .sdr-cats{padding:0 7px 5px;gap:3px}',
    '  #sd-radio .sdr-cat{font-size:10px;height:21px}',
    '  .sdr-list{margin:0 7px;padding:3px;border-radius:12px}',
    '  #sd-radio .sdr-row{padding:4px 5px;gap:6px}',
    '  .sdr-row-thumb{width:24px;height:24px}',
    '  .sdr-row-name{font-size:11.5px}',
    '  .sdr-row-sub{font-size:10px}',
    '  .sdr-foot{padding:4px 10px 5px}',
    '}',

    '@media (prefers-color-scheme:dark){',
    '  #sd-radio{',
    '    --bg:#141416;--card:rgba(40,40,45,.80);--card-soft:rgba(28,28,32,.76);--line:rgba(255,255,255,.09);',
    '    --text:#f5f4f2;--sub:#a4a09a;--muted:#726e68;--accent:#ff763d;--accent2:#ff9866;--accent-soft:rgba(255,118,61,.18);',
    '    --track-bg:rgba(240,235,230,.16);--shadow:0 1px 2px rgba(0,0,0,.35),0 8px 22px rgba(0,0,0,.32);',
    '    background:radial-gradient(115% 65% at 0% 0%,rgba(255,118,61,.25),transparent 58%),radial-gradient(90% 55% at 100% 0%,rgba(255,176,82,.14),transparent 55%),var(--bg);',
    '  }',
    '  #sd-radio .sdr-pill-btn,#sd-radio .sdr-cat{background:rgba(54,54,60,.82)}',
    '  #sd-radio .sdr-pill-btn:hover,#sd-radio .sdr-cat:hover{background:var(--accent-soft)}',
    '  #sd-radio .sdr-cat.is-on{background:linear-gradient(145deg,var(--accent2),#e85a22)}',
    '  #sd-radio .sdr-row:hover{background:rgba(255,255,255,.06)}',
    '  #sd-radio .sdr-ctrl-btn{background:rgba(255,255,255,.08)}',
    '  .sdr-copy-badge{background:rgba(255,255,255,.10)}',
    '  .sdr-range::-webkit-slider-thumb{background:#f2f2f7}',
    '}',

    '@media (prefers-reduced-motion:reduce){',
    '  #sd-radio *,#sd-radio *::before,#sd-radio *::after{animation:none!important;transition:none!important}',
    '}'
  ].join('\n');

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mount, { once: true });
  } else {
    mount();
  }
})();
