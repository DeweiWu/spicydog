// ==UserScript==
// @name 迷你残局卡
// @name:en Chess Puzzle
// @description 把 Lichess 战术残局变成刘海里的迷你棋盘：即开即走、提示与下一题
// @description:en Solve Lichess chess puzzles right from your notch with hints and instant next puzzle.
// @version 1.0.0
// @url https://lichess.org/training
// @match https://lichess.org/training
// @match https://lichess.org/training/*
// @run-at document-end
// @grant none
// ==/UserScript==
(() => {
  'use strict';

  const TOP_ID = 'sd-chess-top';
  const BOT_ID = 'sd-chess-bot';
  const STYLE_ID = 'sd-chess-style';
  if (document.getElementById(TOP_ID) || window.__sdChessPending) return;

  const NS = 'http://www.w3.org/2000/svg';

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

  const ICONS = {
    hint: [
      'M10 2.6a5.2 5.2 0 0 0-3.3 9.2c.5.5.8 1.1.9 1.8h4.8c.1-.7.4-1.3.9-1.8A5.2 5.2 0 0 0 10 2.6z',
      'M8 15.6h4',
      'M8.6 17.6h2.8'
    ],
    eye: [
      'M2.2 10s2.8-4.8 7.8-4.8 7.8 4.8 7.8 4.8-2.8 4.8-7.8 4.8S2.2 10 2.2 10z',
      'M10 7.7a2.3 2.3 0 1 0 0 4.6 2.3 2.3 0 0 0 0-4.6z'
    ],
    next: [
      'M4.5 10h11',
      'M11 5.5 15.5 10 11 14.5'
    ],
    expand: [
      'M12.5 3.5h4v4',
      'M16.5 3.5 11 9',
      'M7.5 16.5h-4v-4',
      'M3.5 16.5 9 11'
    ],
    back: [
      'M12.5 5 7.5 10l5 5'
    ],
    link: [
      'M11 4.5h4.5V9',
      'M15.5 4.5 9.5 10.5',
      'M13.5 11.5v3a1.5 1.5 0 0 1-1.5 1.5H5.5A1.5 1.5 0 0 1 4 14.5V8a1.5 1.5 0 0 1 1.5-1.5h3'
    ]
  };

  function openExternal(url) {
    if (!url) return;
    try {
      const safe = new URL(url, location.origin).href;
      if (window.SpicyDog && typeof window.SpicyDog.openInBrowser === 'function') {
        window.SpicyDog.openInBrowser(safe);
      } else {
        window.open(safe, '_blank', 'noopener,noreferrer');
      }
    } catch (_) {}
  }

  const site = {
    boardWrap: () => document.querySelector('.puzzle__board .cg-wrap'),
    cgBoard: () => document.querySelector('.puzzle__board cg-board'),
    feedback: () => document.querySelector('.puzzle__feedback'),
    viewSolutionBtns: () => [...document.querySelectorAll('.puzzle__feedback .view_solution button, .puzzle__feedback .view_solution a')],
    continueBtn: () => document.querySelector('.puzzle__feedback .continue, .puzzle__tools .continue'),
    puzzleLink: () => document.querySelector('.puzzle__side__metas .infos.puzzle a[href*="/training/"], .puzzle__infos a[href*="/training/"]'),
    ready() {
      return !!site.cgBoard() && document.querySelectorAll('.puzzle__board cg-board piece').length > 0 && !!site.feedback();
    }
  };

  function readState() {
    const fb = site.feedback();
    const wrap = site.boardWrap();
    const cls = fb ? fb.classList : null;

    let side = 'white';
    if (wrap && wrap.classList.contains('orientation-black')) {
      side = 'black';
    } else if (fb && fb.querySelector('piece.black')) {
      side = 'black';
    }

    let phase = 'play';
    if (cls) {
      if (cls.contains('after') || cls.contains('win') || !!site.continueBtn()) {
        phase = 'complete';
      } else if (cls.contains('fail')) {
        phase = 'fail';
      } else if (cls.contains('good')) {
        phase = 'good';
      } else {
        phase = 'play';
      }
    }

    const link = site.puzzleLink();
    const href = link ? link.getAttribute('href') : '';
    const idMatch = href ? href.match(/\/training\/([A-Za-z0-9]+)/) : null;
    const puzzleId = idMatch ? idMatch[1] : (link ? (link.textContent || '').replace(/[^A-Za-z0-9]/g, '') : '');

    let rating = '';
    const infos = document.querySelector('.puzzle__side__metas .infos.puzzle');
    if (infos) {
      const strongs = infos.querySelectorAll('p strong');
      for (const st of strongs) {
        const parentText = (st.parentElement && st.parentElement.textContent) || '';
        const val = (st.textContent || '').trim();
        if (/^\d{3,4}$/.test(val) && !/times|次/i.test(parentText)) {
          rating = val;
          break;
        }
      }
    }

    const hasContinue = !!site.continueBtn();
    const solBtns = site.viewSolutionBtns();

    return {
      side,
      phase,
      puzzleId,
      puzzleUrl: puzzleId ? 'https://lichess.org/training/' + puzzleId : location.href,
      rating,
      hasContinue,
      hasHint: solBtns.length >= 1,
      hasSolution: solBtns.length >= 2 || solBtns.length === 1
    };
  }

  let viewedSolutionId = '';
  let lastPuzzleId = '';
  let skipTimer = 0;
  let lastBoardSize = 0;
  let lastBoardWrap = null;
  let resizeRaf = 0;

  function computeBoardSize() {
    const vw = Math.max(200, window.innerWidth || 300);
    const vh = Math.max(240, window.innerHeight || 360);
    const padX = vw <= 260 ? 16 : 24;
    const chromeH = 38 + 40 + 10;
    const avail = Math.min(vw - padX, vh - chromeH);
    const snapped = Math.floor(Math.max(160, avail) / 8) * 8;
    return Math.min(480, snapped);
  }

  function syncBoardSize(force) {
    if (!document.documentElement.classList.contains('sd-chess-mini')) return;
    const size = computeBoardSize();
    const wrap = site.boardWrap();
    const changed = force || size !== lastBoardSize || wrap !== lastBoardWrap;
    lastBoardSize = size;
    lastBoardWrap = wrap;
    document.documentElement.style.setProperty('--sd-board', size + 'px');

    const pb = document.querySelector('.puzzle__board');
    if (pb) {
      pb.style.setProperty('width', size + 'px', 'important');
      pb.style.setProperty('height', size + 'px', 'important');
    }
    if (wrap) {
      wrap.style.setProperty('width', size + 'px', 'important');
      wrap.style.setProperty('height', size + 'px', 'important');
    }
    if (changed) {
      window.scrollTo(0, 0);
      window.dispatchEvent(new Event('resize'));
    }
  }

  function scheduleBoardSync(force) {
    if (resizeRaf) cancelAnimationFrame(resizeRaf);
    resizeRaf = requestAnimationFrame(() => {
      resizeRaf = 0;
      syncBoardSize(force);
    });
  }

  function mount() {
    if (document.getElementById(TOP_ID) || !site.ready()) return;

    const style = document.createElement('style');
    style.id = STYLE_ID;
    style.textContent = CSS;
    document.head.append(style);

    // Top status bar
    const topBar = el('header');
    topBar.id = TOP_ID;
    topBar.setAttribute('aria-label', '迷你残局状态栏');

    const statusGroup = el('div', 'sdc-status');
    const dot = el('span', 'sdc-dot');
    const statusText = el('span', 'sdc-state-text', '轮到白方走');
    statusGroup.append(dot, statusText);

    const metaBtn = el('button', 'sdc-meta');
    metaBtn.type = 'button';
    metaBtn.setAttribute('title', '在浏览器中打开此题');
    const metaLabel = el('span', 'sdc-meta-text', '#—');
    metaBtn.append(metaLabel, svg(ICONS.link, 'sdc-meta-ico'));

    const backMiniBtn = el('button', 'sdc-back-mini');
    backMiniBtn.type = 'button';
    backMiniBtn.append(svg(ICONS.back, 'sdc-ico'), el('span', '', '返回迷你'));

    topBar.append(statusGroup, metaBtn, backMiniBtn);

    // Bottom action bar
    const botBar = el('footer');
    botBar.id = BOT_ID;
    botBar.setAttribute('aria-label', '残局操作栏');

    const hintBtn = el('button', 'sdc-btn sdc-hint');
    hintBtn.type = 'button';
    hintBtn.setAttribute('aria-label', '提示');
    hintBtn.append(svg(ICONS.hint, 'sdc-ico'), el('span', '', '提示'));

    const solBtn = el('button', 'sdc-btn sdc-sol');
    solBtn.type = 'button';
    solBtn.setAttribute('aria-label', '查看答案');
    const solLabel = el('span', '', '答案');
    solBtn.append(svg(ICONS.eye, 'sdc-ico'), solLabel);

    const nextBtn = el('button', 'sdc-btn sdc-next');
    nextBtn.type = 'button';
    nextBtn.setAttribute('aria-label', '下一题');
    nextBtn.append(el('span', '', '下一题'), svg(ICONS.next, 'sdc-ico'));

    const origBtn = el('button', 'sdc-btn sdc-orig');
    origBtn.type = 'button';
    origBtn.setAttribute('aria-label', '切换到完整原页');
    origBtn.setAttribute('title', '切换到完整原页');
    origBtn.append(svg(ICONS.expand, 'sdc-ico'), el('span', 'sdc-orig-text', '原页'));

    botBar.append(hintBtn, solBtn, nextBtn, origBtn);

    document.body.append(topBar, botBar);

    let currentState = readState();
    lastPuzzleId = currentState.puzzleId;

    function updateUI() {
      const st = readState();
      currentState = st;

      if (st.puzzleId && st.puzzleId !== lastPuzzleId) {
        lastPuzzleId = st.puzzleId;
        viewedSolutionId = '';
        if (skipTimer) {
          clearTimeout(skipTimer);
          skipTimer = 0;
        }
        scheduleBoardSync(true);
      } else if (site.boardWrap() !== lastBoardWrap) {
        scheduleBoardSync(true);
      }

      dot.className = 'sdc-dot';
      topBar.classList.remove('is-good', 'is-fail', 'is-done');
      if (st.phase === 'complete') {
        const wasViewed = viewedSolutionId && viewedSolutionId === st.puzzleId;
        dot.classList.add(wasViewed ? 'is-viewed' : 'is-done');
        topBar.classList.add('is-done');
        statusText.textContent = wasViewed ? '已看答案' : '答对了！';
      } else if (st.phase === 'fail') {
        dot.classList.add('is-fail');
        topBar.classList.add('is-fail');
        statusText.textContent = '再试一次';
      } else if (st.phase === 'good') {
        dot.classList.add('is-good');
        topBar.classList.add('is-good');
        statusText.textContent = '好棋，继续';
      } else {
        dot.classList.add(st.side === 'black' ? 'is-black' : 'is-white');
        statusText.textContent = st.side === 'black' ? '轮到黑方走' : '轮到白方走';
      }

      const narrow = (window.innerWidth || 300) <= 260;
      if (st.rating && st.puzzleId) {
        metaLabel.textContent = narrow ? st.rating : (st.rating + ' · #' + st.puzzleId);
      } else if (st.puzzleId) {
        metaLabel.textContent = '#' + st.puzzleId;
      } else if (st.rating) {
        metaLabel.textContent = st.rating;
      } else {
        metaLabel.textContent = 'Lichess';
      }

      const isComplete = st.phase === 'complete';
      hintBtn.disabled = isComplete || !st.hasHint;
      solBtn.disabled = !isComplete && !st.hasSolution;
      solLabel.textContent = isComplete ? '复盘' : '答案';
      solBtn.setAttribute('aria-label', isComplete ? '在浏览器复盘' : '查看答案');
      nextBtn.classList.toggle('is-primary', isComplete);
    }

    function setOriginal(open) {
      document.documentElement.classList.toggle('sd-chess-mini', !open);
      document.documentElement.classList.toggle('sd-chess-original', open);
      const pb = document.querySelector('.puzzle__board');
      const wrap = site.boardWrap();
      if (open) {
        if (pb) { pb.style.removeProperty('width'); pb.style.removeProperty('height'); }
        if (wrap) { wrap.style.removeProperty('width'); wrap.style.removeProperty('height'); }
        window.dispatchEvent(new Event('resize'));
      } else {
        window.scrollTo(0, 0);
        scheduleBoardSync(true);
        setTimeout(() => syncBoardSize(true), 120);
      }
    }

    metaBtn.addEventListener('click', () => openExternal(currentState.puzzleUrl));

    hintBtn.addEventListener('click', () => {
      const btns = site.viewSolutionBtns();
      if (btns[0]) {
        btns[0].click();
        window.scrollTo(0, 0);
      }
    });

    solBtn.addEventListener('click', () => {
      if (currentState.phase === 'complete') {
        openExternal(currentState.puzzleUrl);
        return;
      }
      const btns = site.viewSolutionBtns();
      const target = btns.length >= 2 ? btns[btns.length - 1] : btns[0];
      if (target) {
        viewedSolutionId = currentState.puzzleId || '__viewed__';
        target.click();
        window.scrollTo(0, 0);
        setTimeout(updateUI, 80);
      }
    });

    nextBtn.addEventListener('click', () => {
      const cont = site.continueBtn();
      if (cont) {
        cont.click();
        window.scrollTo(0, 0);
        setTimeout(() => { updateUI(); scheduleBoardSync(true); }, 250);
        return;
      }
      const btns = site.viewSolutionBtns();
      const target = btns.length >= 2 ? btns[btns.length - 1] : btns[0];
      if (target) {
        viewedSolutionId = currentState.puzzleId || '__viewed__';
        target.click();
        let tries = 0;
        const poll = () => {
          const c = site.continueBtn();
          if (c) {
            c.click();
            window.scrollTo(0, 0);
            setTimeout(() => { updateUI(); scheduleBoardSync(true); }, 250);
            return;
          }
          if (++tries < 20) skipTimer = setTimeout(poll, 100);
        };
        skipTimer = setTimeout(poll, 120);
      }
    });

    origBtn.addEventListener('click', () => setOriginal(true));
    backMiniBtn.addEventListener('click', () => setOriginal(false));

    window.addEventListener('resize', () => {
      if (document.documentElement.classList.contains('sd-chess-mini')) {
        syncBoardSize(false);
        updateUI();
      }
    });

    const mainEl = document.querySelector('main.puzzle') || document.body;
    let rafUpdate = 0;
    const mo = new MutationObserver(() => {
      if (rafUpdate) return;
      rafUpdate = requestAnimationFrame(() => {
        rafUpdate = 0;
        updateUI();
      });
    });
    mo.observe(mainEl, { childList: true, subtree: true, attributes: true, attributeFilter: ['class'] });

    document.documentElement.classList.add('sd-chess-mini');
    updateUI();
    syncBoardSize(true);
    setTimeout(() => {
      syncBoardSize(true);
      updateUI();
      document.documentElement.setAttribute('data-spicydog-ready', 'true');
    }, 120);
  }

  const CSS = `
html.sd-chess-mini,
html.sd-chess-mini body {
  width: 100% !important;
  height: 100% !important;
  margin: 0 !important;
  padding: 0 !important;
  overflow: hidden !important;
  --sdc-bg: #f6f5f2;
  --sdc-bar: rgba(246, 245, 242, 0.88);
  --sdc-btn: rgba(255, 255, 255, 0.88);
  --sdc-btn-hover: #ffffff;
  --sdc-line: rgba(28, 24, 20, 0.09);
  --sdc-text: #1d1d1f;
  --sdc-sub: #6e6e73;
  --sdc-accent: #5e9b20;
  --sdc-accent2: #72b32d;
  --sdc-board-border: rgba(38, 26, 16, 0.16);
  --sdc-board-shadow: 0 2px 6px rgba(20, 14, 8, 0.09), 0 10px 26px rgba(20, 14, 8, 0.12);
  background:
    radial-gradient(120% 60% at 0% 0%, rgba(181, 136, 99, 0.16), transparent 58%),
    radial-gradient(100% 55% at 100% 0%, rgba(98, 153, 36, 0.10), transparent 55%),
    var(--sdc-bg) !important;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif !important;
  -webkit-font-smoothing: antialiased;
}

html.sd-chess-mini body > :not(#main-wrap):not(#sd-chess-top):not(#sd-chess-bot) {
  display: none !important;
}

html.sd-chess-mini #main-wrap {
  position: fixed !important;
  top: 38px !important;
  bottom: 40px !important;
  left: 0 !important;
  right: 0 !important;
  margin: 0 !important;
  padding: 0 !important;
  width: 100% !important;
  max-width: none !important;
  min-height: 0 !important;
  height: auto !important;
  display: flex !important;
  align-items: center !important;
  justify-content: center !important;
  background: transparent !important;
  overflow: hidden !important;
  z-index: 10 !important;
}

html.sd-chess-mini main.puzzle {
  display: flex !important;
  align-items: center !important;
  justify-content: center !important;
  width: 100% !important;
  height: 100% !important;
  margin: 0 !important;
  padding: 0 !important;
  max-width: none !important;
  grid-template: none !important;
  background: transparent !important;
}

html.sd-chess-mini main.puzzle > :not(.puzzle__board) {
  display: none !important;
}

html.sd-chess-mini .puzzle__board {
  position: relative !important;
  flex: none !important;
  width: var(--sd-board, 272px) !important;
  height: var(--sd-board, 272px) !important;
  margin: 0 !important;
  padding: 0 !important;
  border-radius: 8px !important;
  overflow: hidden !important;
  box-shadow: var(--sdc-board-shadow) !important;
  border: 1px solid var(--sdc-board-border) !important;
  box-sizing: content-box !important;
}

html.sd-chess-mini .puzzle__board .cg-wrap {
  width: var(--sd-board, 272px) !important;
  height: var(--sd-board, 272px) !important;
  border-radius: 7px !important;
  overflow: hidden !important;
}

html.sd-chess-mini .puzzle__board cg-container {
  border-radius: 7px !important;
}

html.sd-chess-mini .puzzle__board coords {
  font-size: 8.5px !important;
  font-weight: 600 !important;
  opacity: 0.78 !important;
}

#sd-chess-top {
  position: fixed;
  top: 0;
  left: 0;
  right: 0;
  height: 38px;
  padding: 0 13px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  z-index: 2147483640;
  box-sizing: border-box;
  color: var(--sdc-text, #1d1d1f);
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
  user-select: none;
  -webkit-user-select: none;
}

#sd-chess-top button,
#sd-chess-bot button {
  all: unset;
  box-sizing: border-box;
  cursor: pointer;
  font-family: inherit;
  user-select: none;
  -webkit-user-select: none;
  transition: background 0.15s ease, color 0.15s ease, transform 0.12s ease, opacity 0.15s ease, border-color 0.15s ease;
}

#sd-chess-top button:active:not(:disabled),
#sd-chess-bot button:active:not(:disabled) {
  transform: scale(0.96);
}

.sdc-status {
  display: flex;
  align-items: center;
  gap: 7px;
  min-width: 0;
  flex: 1 1 auto;
}

.sdc-dot {
  width: 11px;
  height: 11px;
  border-radius: 50%;
  flex: none;
  box-sizing: border-box;
  transition: background 0.2s ease, box-shadow 0.2s ease;
}

.sdc-dot.is-white {
  background: radial-gradient(circle at 35% 30%, #ffffff, #e8e6e1);
  border: 1.5px solid rgba(28, 24, 20, 0.32);
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.12);
}

.sdc-dot.is-black {
  background: radial-gradient(circle at 35% 30%, #48484f, #1a1a1e);
  border: 1.5px solid rgba(255, 255, 255, 0.28);
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.25);
}

.sdc-dot.is-good {
  background: #34c759;
  box-shadow: 0 0 0 3px rgba(52, 199, 89, 0.22);
}

.sdc-dot.is-fail {
  background: #ff453a;
  box-shadow: 0 0 0 3px rgba(255, 69, 58, 0.20);
}

.sdc-dot.is-done {
  background: #30d158;
  box-shadow: 0 0 0 3px rgba(48, 209, 88, 0.24);
}

.sdc-dot.is-viewed {
  background: #ff9f0a;
  box-shadow: 0 0 0 3px rgba(255, 159, 10, 0.22);
}

.sdc-state-text {
  font-size: 12.5px;
  font-weight: 600;
  letter-spacing: -0.01em;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

#sd-chess-top.is-fail .sdc-state-text {
  color: #d93025;
}

#sd-chess-top.is-good .sdc-state-text,
#sd-chess-top.is-done .sdc-state-text {
  color: #3a7a0e;
}

#sd-chess-top .sdc-meta {
  display: inline-flex;
  align-items: center;
  gap: 3px;
  height: 22px;
  padding: 0 7px;
  border-radius: 999px;
  background: var(--sdc-btn, rgba(255, 255, 255, 0.85));
  border: 1px solid var(--sdc-line, rgba(0, 0, 0, 0.08));
  color: var(--sdc-sub, #6e6e73);
  font-size: 10.5px;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  flex: none;
  white-space: nowrap;
}

#sd-chess-top .sdc-meta:hover {
  color: var(--sdc-text, #1d1d1f);
  background: var(--sdc-btn-hover, #ffffff);
}

.sdc-meta-ico {
  width: 10px;
  height: 10px;
  stroke: currentColor;
  stroke-width: 1.8;
  stroke-linecap: round;
  stroke-linejoin: round;
  fill: none;
  opacity: 0.72;
}

#sd-chess-top .sdc-back-mini {
  display: none;
  align-items: center;
  gap: 3px;
  height: 26px;
  padding: 0 10px;
  border-radius: 999px;
  background: var(--sdc-btn, rgba(255, 255, 255, 0.92));
  border: 1px solid var(--sdc-line, rgba(0, 0, 0, 0.12));
  color: var(--sdc-text, #1d1d1f);
  font-size: 11.5px;
  font-weight: 600;
  flex: none;
}

#sd-chess-bot {
  position: fixed;
  bottom: 0;
  left: 0;
  right: 0;
  height: 40px;
  padding: 0 13px 4px;
  display: flex;
  align-items: center;
  gap: 6px;
  z-index: 2147483640;
  box-sizing: border-box;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
}

#sd-chess-bot .sdc-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 4px;
  height: 28px;
  padding: 0 9px;
  border-radius: 8px;
  background: var(--sdc-btn, rgba(255, 255, 255, 0.88));
  border: 1px solid var(--sdc-line, rgba(0, 0, 0, 0.09));
  color: var(--sdc-text, #1d1d1f);
  font-size: 11.5px;
  font-weight: 500;
  white-space: nowrap;
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.04);
  flex: 1 1 0;
  min-width: 0;
}

#sd-chess-bot .sdc-btn:hover:not(:disabled) {
  background: var(--sdc-btn-hover, #ffffff);
}

#sd-chess-bot .sdc-btn:disabled {
  opacity: 0.42;
  cursor: default;
}

#sd-chess-bot .sdc-next {
  flex: 1.25 1 0;
  font-weight: 600;
}

#sd-chess-bot .sdc-next.is-primary {
  background: linear-gradient(145deg, var(--sdc-accent2, #72b32d), var(--sdc-accent, #5e9b20));
  border-color: transparent;
  color: #ffffff;
  box-shadow: 0 2px 8px rgba(94, 155, 32, 0.34);
}

#sd-chess-bot .sdc-next.is-primary:hover {
  filter: brightness(1.05);
}

#sd-chess-bot .sdc-orig {
  flex: 0 0 auto;
  padding: 0 8px;
  color: var(--sdc-sub, #6e6e73);
}

#sd-chess-bot .sdc-orig:hover {
  color: var(--sdc-text, #1d1d1f);
}

.sdc-ico {
  width: 13px;
  height: 13px;
  stroke: currentColor;
  stroke-width: 1.75;
  stroke-linecap: round;
  stroke-linejoin: round;
  fill: none;
  flex: none;
}

html.sd-chess-original body {
  padding-top: 38px !important;
}

html.sd-chess-original #sd-chess-top {
  background: rgba(246, 245, 242, 0.94);
  backdrop-filter: blur(12px);
  -webkit-backdrop-filter: blur(12px);
  border-bottom: 1px solid rgba(0, 0, 0, 0.08);
  box-shadow: 0 2px 10px rgba(0, 0, 0, 0.06);
}

html.sd-chess-original #sd-chess-top .sdc-meta {
  display: none;
}

html.sd-chess-original #sd-chess-top .sdc-back-mini {
  display: inline-flex;
}

html.sd-chess-original #sd-chess-bot {
  display: none;
}

@media (max-width: 265px) {
  #sd-chess-top {
    padding: 0 7px;
    gap: 5px;
  }
  .sdc-state-text {
    font-size: 11.5px;
  }
  #sd-chess-top .sdc-meta {
    padding: 0 6px;
    font-size: 10px;
  }
  #sd-chess-bot {
    padding: 0 7px 4px;
    gap: 4px;
  }
  #sd-chess-bot .sdc-btn {
    padding: 0 5px;
    font-size: 11px;
    gap: 2px;
  }
  #sd-chess-bot .sdc-hint .sdc-ico,
  #sd-chess-bot .sdc-sol .sdc-ico {
    display: none;
  }
  #sd-chess-bot .sdc-orig {
    padding: 0 6px;
  }
  #sd-chess-bot .sdc-orig .sdc-orig-text {
    display: none;
  }
}

@media (prefers-color-scheme: dark) {
  html.sd-chess-mini,
  html.sd-chess-mini body {
    --sdc-bg: #151518;
    --sdc-bar: rgba(21, 21, 24, 0.88);
    --sdc-btn: rgba(46, 46, 52, 0.86);
    --sdc-btn-hover: rgba(62, 62, 70, 0.96);
    --sdc-line: rgba(255, 255, 255, 0.10);
    --sdc-text: #f5f5f7;
    --sdc-sub: #a1a1a8;
    --sdc-accent: #5d9b1e;
    --sdc-accent2: #76ba2f;
    --sdc-board-border: rgba(255, 255, 255, 0.14);
    --sdc-board-shadow: 0 3px 10px rgba(0, 0, 0, 0.45), 0 12px 28px rgba(0, 0, 0, 0.42);
    background:
      radial-gradient(120% 60% at 0% 0%, rgba(181, 136, 99, 0.22), transparent 58%),
      radial-gradient(100% 55% at 100% 0%, rgba(98, 153, 36, 0.14), transparent 55%),
      var(--sdc-bg) !important;
  }
  #sd-chess-top.is-fail .sdc-state-text {
    color: #ff6961;
  }
  #sd-chess-top.is-good .sdc-state-text,
  #sd-chess-top.is-done .sdc-state-text {
    color: #7cd64a;
  }
  html.sd-chess-original #sd-chess-top {
    background: rgba(26, 26, 30, 0.94);
    color: #f5f5f7;
    border-bottom-color: rgba(255, 255, 255, 0.10);
  }
  html.sd-chess-original #sd-chess-top .sdc-back-mini {
    background: rgba(54, 54, 60, 0.92);
    border-color: rgba(255, 255, 255, 0.14);
    color: #f5f5f7;
  }
}

@media (prefers-reduced-motion: reduce) {
  #sd-chess-top *, #sd-chess-bot * {
    transition: none !important;
  }
}
`;

  if (site.ready()) {
    mount();
    return;
  }

  window.__sdChessPending = true;
  const waiter = new MutationObserver(() => {
    if (!site.ready()) return;
    waiter.disconnect();
    window.__sdChessPending = false;
    mount();
  });
  waiter.observe(document.documentElement, { childList: true, subtree: true });
  setTimeout(() => {
    waiter.disconnect();
    window.__sdChessPending = false;
    if (site.ready()) {
      mount();
    } else {
      document.documentElement.setAttribute('data-spicydog-ready', 'true');
    }
  }, 15000);
})();
