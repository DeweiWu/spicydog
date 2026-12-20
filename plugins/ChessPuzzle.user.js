// ==UserScript==
// @name 迷你残局卡
// @name:en Chess Puzzle
// @description 刘海里的迷你残局卡：国象 Lichess 战术题与中国象棋经典残局，两种模式可切换
// @description:en Mini endgame card for your notch: Lichess chess puzzles and classic Xiangqi endgames, switchable.
// @version 1.1.0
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


  // ===================== 象棋 (Xiangqi) mode =====================
  const XQ_MODE_KEY = 'sd-chess-mode';
  const XQ_IDX_KEY = 'sd-xq-index';
  const XQ_SOLVED_KEY = 'sd-xq-solved';
  const XQ_SVG = 'http://www.w3.org/2000/svg';

  const XQEngine = (() => {
    const inB = (r, c) => r >= 0 && r < 10 && c >= 0 && c < 9;
    const isRed = p => p >= 'A' && p <= 'Z';
    const side = p => p === '.' ? 0 : (isRed(p) ? 1 : -1);
    const inPalace = (r, c, s) => c >= 3 && c <= 5 && (s === 1 ? r >= 7 : r <= 2);
    const ownHalf = (r, s) => s === 1 ? r >= 5 : r <= 4;

    function pseudo(b, i, out) {
      const p = b[i];
      const s = side(p);
      const t = p.toUpperCase();
      const r = (i / 9) | 0, c = i % 9;
      const add = (nr, nc) => {
        if (!inB(nr, nc)) return false;
        const j = nr * 9 + nc;
        const q = b[j];
        if (q === '.') { out.push(j); return true; }
        if (side(q) !== s) out.push(j);
        return false;
      };
      if (t === 'K') {
        for (const [dr, dc] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          const nr = r + dr, nc = c + dc;
          if (inPalace(nr, nc, s)) add(nr, nc);
        }
      } else if (t === 'A') {
        for (const [dr, dc] of [[1,1],[1,-1],[-1,1],[-1,-1]]) {
          const nr = r + dr, nc = c + dc;
          if (inPalace(nr, nc, s)) add(nr, nc);
        }
      } else if (t === 'B') {
        for (const [dr, dc] of [[2,2],[2,-2],[-2,2],[-2,-2]]) {
          const nr = r + dr, nc = c + dc;
          if (!inB(nr, nc) || !ownHalf(nr, s)) continue;
          if (b[(r + dr / 2) * 9 + (c + dc / 2)] !== '.') continue;
          add(nr, nc);
        }
      } else if (t === 'N') {
        const L = [[-2,-1,-1,0],[-2,1,-1,0],[2,-1,1,0],[2,1,1,0],[-1,-2,0,-1],[1,-2,0,-1],[-1,2,0,1],[1,2,0,1]];
        for (const [dr, dc, lr, lc] of L) {
          const nr = r + dr, nc = c + dc;
          if (!inB(nr, nc)) continue;
          if (b[(r + lr) * 9 + (c + lc)] !== '.') continue;
          add(nr, nc);
        }
      } else if (t === 'R') {
        for (const [dr, dc] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          let nr = r + dr, nc = c + dc;
          while (inB(nr, nc)) { if (!add(nr, nc)) break; nr += dr; nc += dc; }
        }
      } else if (t === 'C') {
        for (const [dr, dc] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          let nr = r + dr, nc = c + dc;
          while (inB(nr, nc) && b[nr * 9 + nc] === '.') { out.push(nr * 9 + nc); nr += dr; nc += dc; }
          if (!inB(nr, nc)) continue;
          nr += dr; nc += dc;
          while (inB(nr, nc) && b[nr * 9 + nc] === '.') { nr += dr; nc += dc; }
          if (inB(nr, nc) && side(b[nr * 9 + nc]) === -s) out.push(nr * 9 + nc);
        }
      } else if (t === 'P') {
        const f = s === 1 ? -1 : 1;
        add(r + f, c);
        const crossed = s === 1 ? r <= 4 : r >= 5;
        if (crossed) { add(r, c - 1); add(r, c + 1); }
      }
    }

    function kingsFace(b) {
      const k1 = b.indexOf('K'), k2 = b.indexOf('k');
      if (k1 < 0 || k2 < 0) return false;
      if (k1 % 9 !== k2 % 9) return false;
      const c = k1 % 9;
      const a = Math.min((k1 / 9) | 0, (k2 / 9) | 0), z = Math.max((k1 / 9) | 0, (k2 / 9) | 0);
      for (let r = a + 1; r < z; r++) if (b[r * 9 + c] !== '.') return false;
      return true;
    }

    function inCheck(b, s) {
      const ki = b.indexOf(s === 1 ? 'K' : 'k');
      if (ki < 0) return true;
      if (kingsFace(b)) return true;
      const buf = [];
      for (let i = 0; i < 90; i++) {
        if (side(b[i]) !== -s) continue;
        buf.length = 0;
        pseudo(b, i, buf);
        if (buf.indexOf(ki) >= 0) return true;
      }
      return false;
    }

    function make(b, f, t) {
      const a = b.split('');
      a[t] = a[f]; a[f] = '.';
      return a.join('');
    }

    function legalMoves(b, s) {
      const res = [];
      const buf = [];
      for (let i = 0; i < 90; i++) {
        if (side(b[i]) !== s) continue;
        buf.length = 0;
        pseudo(b, i, buf);
        for (const j of buf) {
          const nb = make(b, i, j);
          if (!inCheck(nb, s)) res.push([i, j]);
        }
      }
      return res;
    }

    // --- mate solver: can Red force a win (将死 or 困毙) within n Red moves? ---
    function redWinsWithin(b, n) {
      const moves = legalMoves(b, 1);
      for (const [f, t] of moves) {
        const nb = make(b, f, t);
        const replies = legalMoves(nb, -1);
        if (replies.length === 0) return true;
        if (n <= 1) continue;
        let all = true;
        for (const [bf, bt] of replies) {
          if (!redWinsWithin(make(nb, bf, bt), n - 1)) { all = false; break; }
        }
        if (all) return true;
      }
      return false;
    }

    function winningMoves(b, n) {
      const out = [];
      for (const [f, t] of legalMoves(b, 1)) {
        const nb = make(b, f, t);
        const replies = legalMoves(nb, -1);
        if (replies.length === 0) { out.push([f, t]); continue; }
        if (n <= 1) continue;
        let all = true;
        for (const [bf, bt] of replies) {
          if (!redWinsWithin(make(nb, bf, bt), n - 1)) { all = false; break; }
        }
        if (all) out.push([f, t]);
      }
      return out;
    }

    function mateDistance(b, maxN) {
      for (let k = 1; k <= maxN; k++) if (redWinsWithin(b, k)) return k;
      return 0;
    }

    function bestDefense(b, n) {
      const replies = legalMoves(b, -1);
      if (!replies.length) return null;
      let best = null, bestScore = -1;
      for (const [f, t] of replies) {
        const nb = make(b, f, t);
        let score = 99;
        for (let k = 1; k <= n; k++) { if (redWinsWithin(nb, k)) { score = k; break; } }
        if (score > bestScore) { bestScore = score; best = [f, t]; }
      }
      return best;
    }

    function bestWinningMove(b, n) {
      const wm = winningMoves(b, n);
      let best = null, bestLen = 99;
      for (const m of wm) {
        const nb = make(b, m[0], m[1]);
        const reps = legalMoves(nb, -1);
        if (!reps.length) return m;
        let worst = 0;
        for (const rr of reps) {
          const nb2 = make(nb, rr[0], rr[1]);
          let k = 99;
          for (let q = 1; q < n; q++) { if (redWinsWithin(nb2, q)) { k = q; break; } }
          worst = Math.max(worst, k);
        }
        if (worst < bestLen) { bestLen = worst; best = m; }
      }
      return best;
    }

    return { side, inCheck, make, legalMoves, winningMoves, mateDistance, redWinsWithin, bestDefense, bestWinningMove };
  })();

  const XQ_PUZZLES = [{"name":"卧槽马","n":1,"rows":[".........","....a....","....ka...","...N.....",".........",".........",".........","...K.....",".........","........."]},{"name":"钓鱼马","n":1,"rows":[".....a...",".....k...",".....a...",".........","..N......",".........",".........",".........",".........","....K...."]},{"name":"挂角马","n":1,"rows":["N..a.....","...k.....","...a.....",".........",".........",".........",".........","....K....",".........","........."]},{"name":"八角马","n":1,"rows":[".........","....a....","....ka...",".........",".........",".....N...",".........",".........","...K.....","........."]},{"name":"重炮","n":1,"rows":["....ka...",".........",".........","...C.....","......b..",".........",".........","...K.....",".........","....C...."]},{"name":"闷宫","n":1,"rows":["..C.k....","....a....",".........",".........","......b..",".........","...C.....","...K.....",".........","........."]},{"name":"立马车","n":1,"rows":[".....a...","....P....","...k.....",".........","........P",".........",".N.......","....K....",".........","........."]},{"name":"双车胁士","n":1,"rows":["......R..",".........","...k.P...",".........",".........",".........",".........","........p",".........",".....K..."]},{"name":"车马冷着","n":1,"rows":[".........",".........",".C..k....","....N....","......b..",".........",".........",".....K...",".........","........."]},{"name":"车卒争先","n":1,"rows":[".........","...k.....",".........",".........","........N",".........",".........","......R..",".........","....K...n"]},{"name":"双车错","n":2,"rows":["....k....",".........",".........","R........","........R",".........",".........",".........",".........","...K....."]},{"name":"沉底车","n":2,"rows":[".....k...",".........","c....a...",".........","n........",".......R.",".........",".........","...K.....",".R......."]},{"name":"车马合围","n":2,"rows":["....k....",".........","N.....R..",".........","....P....","........p","..p......","........p",".........","....K...."]},{"name":"双炮叠攻","n":2,"rows":[".........",".........","b....k...",".........",".......C.","....C....","N........",".........",".........","....K...."]},{"name":"马后炮","n":2,"rows":[".....k...",".....C...",".........",".........",".C....b..",".........",".........",".........","....K....",".c......."]},{"name":"车兵入局","n":2,"rows":[".........","..P.k....",".......R.",".........",".........",".........",".........",".......R.",".p.......","...K....."]},{"name":"双马饮泉","n":2,"rows":[".....Nb..",".....k...",".........",".........","........N",".........",".........",".........","....K....","........."]},{"name":"车炮联攻","n":2,"rows":[".........","...k.....","....b....",".........","....N....","....R....",".........",".........",".....K...","........."]},{"name":"大胆穿心","n":2,"rows":["....k....","....a....",".........",".........",".........",".........",".........","....R....",".........","...K....."]},{"name":"车破士象","n":3,"rows":["....k....","...Ca.P..","..R.b....",".........",".........",".........",".....R...","..p......",".........","...K....."]},{"name":"车兵捉士","n":3,"rows":["...k.P...","....a....","....n....",".........",".........",".........",".........","R....K...",".........","........."]},{"name":"双马盘旋","n":3,"rows":["......R..","...k.....","b........","........P",".......N.","..N......",".........",".........",".....K...","........."]},{"name":"马踏连营","n":3,"rows":["...k.....","....R....",".........",".........","......b..",".........",".........",".....KN..",".........","........."]},{"name":"双炮纵横","n":3,"rows":["..Ca.....",".........","...k.a...",".........","..C......",".........",".........",".........","....K....","........."]},{"name":"车马禁将","n":3,"rows":["...a.....",".........","....k...b",".........",".N.......","...R.....",".........",".........",".....K...","........."]},{"name":"车兵绕底","n":3,"rows":["......b..",".........","....k....",".........",".........",".........",".........",".....K...","........R","........."]}];

  const XQ_NAMES = {
    K: '帅', A: '仕', B: '相', N: '马', R: '车', C: '炮', P: '兵',
    k: '将', a: '士', b: '象', n: '马', r: '车', c: '炮', p: '卒'
  };

  function xqStore(key, val) {
    try {
      if (val === undefined) return localStorage.getItem(key);
      localStorage.setItem(key, val);
    } catch (_) {}
    return null;
  }

  function xqSvgEl(tag, attrs) {
    const n = document.createElementNS(XQ_SVG, tag);
    if (attrs) for (const k of Object.keys(attrs)) n.setAttribute(k, attrs[k]);
    return n;
  }



  function createXiangqi(api) {
    const root = el('div');
    root.id = 'sd-xq';
    root.setAttribute('aria-label', '中国象棋残局');

    const boardBox = el('div', 'xq-board');
    const svgEl = xqSvgEl('svg', { 'class': 'xq-svg' });
    boardBox.append(svgEl);
    root.append(boardBox);

    const gBoard = xqSvgEl('g', { 'class': 'xq-lines' });
    const gMarks = xqSvgEl('g', { 'class': 'xq-marks' });
    const gLast = xqSvgEl('g', { 'class': 'xq-last' });
    const gTargets = xqSvgEl('g', { 'class': 'xq-targets' });
    const gPieces = xqSvgEl('g', { 'class': 'xq-pieces' });
    const gHint = xqSvgEl('g', { 'class': 'xq-hints' });
    const gFx = xqSvgEl('g', { 'class': 'xq-fx' });
    svgEl.append(gBoard, gMarks, gLast, gTargets, gPieces, gHint, gFx);

    const banner = el('div', 'xq-banner');
    const bannerText = el('span', 'xq-banner-text');
    banner.append(bannerText);
    root.append(banner);

    // geometry
    let S = 28, M = 16, W = 0, H = 0;
    const X = c => M + c * S;
    const Y = r => M + r * S;

    const state = {
      index: 0,
      board: '',
      start: '',
      remaining: 1,
      turn: 'red',
      selected: -1,
      legal: [],
      last: null,
      hint: null,
      busy: false,
      done: false,
      viewed: false,
      token: 0,
      solved: new Set(),
      timers: []
    };

    function later(fn, ms) {
      const tk = state.token;
      const id = setTimeout(() => { if (tk === state.token) fn(); }, ms);
      state.timers.push(id);
      return id;
    }
    function clearTimers() {
      for (const id of state.timers) clearTimeout(id);
      state.timers = [];
    }

    function puzzle() { return XQ_PUZZLES[state.index]; }

    function loadProgress() {
      const i = parseInt(xqStore(XQ_IDX_KEY) || '0', 10);
      state.index = Number.isFinite(i) && i >= 0 ? i % XQ_PUZZLES.length : 0;
      try {
        const arr = JSON.parse(xqStore(XQ_SOLVED_KEY) || '[]');
        if (Array.isArray(arr)) state.solved = new Set(arr.filter(n => Number.isInteger(n)));
      } catch (_) {}
    }
    function saveProgress() {
      xqStore(XQ_IDX_KEY, String(state.index));
      xqStore(XQ_SOLVED_KEY, JSON.stringify([...state.solved]));
    }

    // ---------- drawing ----------
    function layout() {
      const vw = Math.max(200, window.innerWidth || 300);
      const vh = Math.max(240, window.innerHeight || 360);
      const narrow = vw <= 260;
      const availW = vw - (narrow ? 12 : 18);
      const availH = vh - 38 - 40 - 8;
      S = Math.floor(Math.min(availW / 9.0, availH / 10.0, 31));
      S = Math.max(16, S);
      M = Math.round(S * 0.5);
      W = 2 * M + 8 * S;
      H = 2 * M + 9 * S;
      svgEl.setAttribute('viewBox', '0 0 ' + W + ' ' + H);
      svgEl.setAttribute('width', String(W));
      svgEl.setAttribute('height', String(H));
      boardBox.style.width = W + 'px';
      boardBox.style.height = H + 'px';
      drawBoard();
      render();
    }

    function line(x1, y1, x2, y2, cls) {
      gBoard.append(xqSvgEl('line', { x1, y1, x2, y2, 'class': cls || 'xq-line' }));
    }

    function drawBoard() {
      while (gBoard.firstChild) gBoard.firstChild.remove();
      while (gMarks.firstChild) gMarks.firstChild.remove();
      // outer frame
      gBoard.append(xqSvgEl('rect', {
        x: X(0) - S * 0.12, y: Y(0) - S * 0.12, width: 8 * S + S * 0.24, height: 9 * S + S * 0.24,
        rx: 2, 'class': 'xq-frame'
      }));
      for (let r = 0; r < 10; r++) line(X(0), Y(r), X(8), Y(r));
      for (let c = 0; c < 9; c++) {
        if (c === 0 || c === 8) line(X(c), Y(0), X(c), Y(9));
        else {
          line(X(c), Y(0), X(c), Y(4));
          line(X(c), Y(5), X(c), Y(9));
        }
      }
      // palaces
      line(X(3), Y(0), X(5), Y(2));
      line(X(5), Y(0), X(3), Y(2));
      line(X(3), Y(7), X(5), Y(9));
      line(X(5), Y(7), X(3), Y(9));

      // river text
      const fs = Math.round(S * 0.5);
      const mkText = (x, str, col) => {
        const t = xqSvgEl('text', {
          x, y: (Y(4) + Y(5)) / 2, 'class': 'xq-river', 'data-col': String(col), 'text-anchor': 'middle',
          'dominant-baseline': 'central', 'font-size': fs
        });
        t.textContent = str;
        gBoard.append(t);
      };
      mkText(X(2), '楚 河', 2);
      mkText(X(6), '汉 界', 6);

      // star markers for cannons & soldiers
      const stars = [[2,1],[2,7],[7,1],[7,7],[3,0],[3,2],[3,4],[3,6],[3,8],[6,0],[6,2],[6,4],[6,6],[6,8]];
      const d = S * 0.09, g = S * 0.07, len = S * 0.16;
      for (const [r, c] of stars) {
        for (const sx of [-1, 1]) {
          if ((c === 0 && sx < 0) || (c === 8 && sx > 0)) continue;
          for (const sy of [-1, 1]) {
            const px = X(c) + sx * g, py = Y(r) + sy * g;
            gMarks.append(xqSvgEl('path', {
              d: 'M' + px + ' ' + (py + sy * len) + ' L' + px + ' ' + py + ' L' + (px + sx * len) + ' ' + py,
              'class': 'xq-star'
            }));
          }
        }
      }
    }

    function pieceNode(p, r, c) {
      const red = XQEngine.side(p) === 1;
      const g = xqSvgEl('g', { 'class': 'xq-piece ' + (red ? 'is-red' : 'is-black'), transform: 'translate(' + X(c) + ' ' + Y(r) + ')' });
      const R = S * 0.43;
      g.append(xqSvgEl('circle', { r: R + S * 0.035, 'class': 'xq-shadow', cy: S * 0.04 }));
      g.append(xqSvgEl('circle', { r: R, 'class': 'xq-disc' }));
      g.append(xqSvgEl('circle', { r: R * 0.8, 'class': 'xq-ring' }));
      const t = xqSvgEl('text', {
        'class': 'xq-char', 'text-anchor': 'middle', 'dominant-baseline': 'central',
        'font-size': Math.round(S * 0.5), y: S * 0.015
      });
      t.textContent = XQ_NAMES[p] || p;
      g.append(t);
      return g;
    }

    function cornerMarks(parent, i, cls) {
      const r = (i / 9) | 0, c = i % 9;
      const x = X(c), y = Y(r), a = S * 0.5, l = S * 0.18;
      for (const sx of [-1, 1]) for (const sy of [-1, 1]) {
        parent.append(xqSvgEl('path', {
          d: 'M' + (x + sx * a) + ' ' + (y + sy * (a - l)) + ' L' + (x + sx * a) + ' ' + (y + sy * a) + ' L' + (x + sx * (a - l)) + ' ' + (y + sy * a),
          'class': cls
        }));
      }
    }

    function render() {
      const b = state.board;
      for (const g of [gPieces, gTargets, gLast, gHint, gFx]) while (g.firstChild) g.firstChild.remove();
      for (const t of gBoard.querySelectorAll('.xq-river')) {
        const col = +t.getAttribute('data-col');
        let covered = false;
        for (let r = 4; r <= 5 && b; r++) for (let c = col - 1; c <= col + 1; c++) if (b[r * 9 + c] !== '.') covered = true;
        t.classList.toggle('is-covered', covered);
      }
      if (!b) return;
      if (state.last) {
        for (const i of state.last) {
          const r = (i / 9) | 0, c = i % 9;
          gLast.append(xqSvgEl('rect', {
            x: X(c) - S * 0.47, y: Y(r) - S * 0.47, width: S * 0.94, height: S * 0.94, rx: S * 0.16, 'class': 'xq-lastmove'
          }));
        }
      }
      for (let i = 0; i < 90; i++) {
        if (b[i] === '.') continue;
        const node = pieceNode(b[i], (i / 9) | 0, i % 9);
        if (i === state.selected) node.classList.add('is-selected');
        gPieces.append(node);
      }
      // check indicator on the king of side to move / mated side
      if (state.turn === 'red' && !state.done && XQEngine.inCheck(b, 1)) markCheck(b.indexOf('K'));
      if (XQEngine.inCheck(b, -1) && state.turn !== 'red' || (state.done && XQEngine.inCheck(b, -1))) markCheck(b.indexOf('k'));
      if (state.selected >= 0) {
        for (const t of state.legal) {
          const r = (t / 9) | 0, c = t % 9;
          if (b[t] === '.') {
            gTargets.append(xqSvgEl('circle', { cx: X(c), cy: Y(r), r: S * 0.13, 'class': 'xq-dot' }));
          } else {
            gTargets.append(xqSvgEl('circle', { cx: X(c), cy: Y(r), r: S * 0.47, 'class': 'xq-capture' }));
          }
        }
      }
      if (state.hint) {
        cornerMarks(gHint, state.hint[0], 'xq-hintmark');
        const r = (state.hint[1] / 9) | 0, c = state.hint[1] % 9;
        gHint.append(xqSvgEl('circle', { cx: X(c), cy: Y(r), r: S * 0.47, 'class': 'xq-hintto' }));
      }
    }

    function markCheck(i) {
      if (i < 0) return;
      const r = (i / 9) | 0, c = i % 9;
      gFx.append(xqSvgEl('circle', { cx: X(c), cy: Y(r), r: S * 0.5, 'class': 'xq-checkring' }));
    }

    // ---------- status ----------
    let bannerTimer = 0;
    function setBanner(text, kind, sticky) {
      bannerText.textContent = text || '';
      banner.className = 'xq-banner' + (kind ? ' is-' + kind : '') + (text ? ' is-show' : '');
      if (bannerTimer) { clearTimeout(bannerTimer); bannerTimer = 0; }
      if (text && !sticky) {
        const tk = state.token;
        bannerTimer = setTimeout(() => { if (tk === state.token) banner.classList.remove('is-show'); }, 1800);
      }
    }

    function refreshChrome() {
      api.onXiangqiStatus();
    }

    function statusInfo() {
      const p = puzzle();
      let text, kind = 'red';
      if (state.done) {
        text = state.viewed ? '已看答案' : '破解成功！';
        kind = state.viewed ? 'viewed' : 'done';
      } else if (state.turn === 'black') {
        text = '黑方应对…';
        kind = 'black';
      } else if (XQEngine.inCheck(state.board, 1)) {
        text = '红方被将军';
        kind = 'fail';
      } else {
        text = p.name;
      }
      return { text, kind, name: p.name, n: p.n, index: state.index, total: XQ_PUZZLES.length, done: state.done };
    }

    // ---------- game flow ----------
    function loadPuzzle(idx) {
      clearTimers();
      state.token++;
      state.index = ((idx % XQ_PUZZLES.length) + XQ_PUZZLES.length) % XQ_PUZZLES.length;
      const p = puzzle();
      state.start = p.rows.join('');
      state.board = state.start;
      state.remaining = p.n;
      state.turn = 'red';
      state.selected = -1;
      state.legal = [];
      state.last = null;
      state.hint = null;
      state.busy = false;
      state.done = false;
      state.viewed = false;
      setBanner('');
      saveProgress();
      render();
      refreshChrome();
    }

    function redMovesFrom(i) {
      return XQEngine.legalMoves(state.board, 1).filter(m => m[0] === i).map(m => m[1]);
    }

    function finish(viewed) {
      state.done = true;
      state.viewed = viewed;
      state.busy = false;
      state.selected = -1;
      state.legal = [];
      state.hint = null;
      if (!viewed) { state.solved.add(state.index); saveProgress(); }
      const mate = XQEngine.inCheck(state.board, -1);
      setBanner(viewed ? '答案演示完毕' : (mate ? '绝杀！破解成功' : '困毙！破解成功'), viewed ? 'viewed' : 'win', true);
      render();
      refreshChrome();
    }

    function tryRedMove(from, to) {
      const before = state.board;
      const after = XQEngine.make(before, from, to);
      state.selected = -1;
      state.legal = [];
      state.hint = null;
      const replies = XQEngine.legalMoves(after, -1);
      state.board = after;
      state.last = [from, to];
      if (replies.length === 0) {
        render();
        finish(false);
        return;
      }
      const rem = state.remaining - 1;
      // 'after' is Black to move: the win is kept only if EVERY Black reply leaves Red a forced win within rem moves
      const keeps = rem >= 1 && replies.every(([bf, bt]) => XQEngine.redWinsWithin(XQEngine.make(after, bf, bt), rem));
      if (!keeps) {
        state.busy = true;
        render();
        refreshChrome();
        setBanner('这步没杀住，换一招', 'warn');
        later(() => {
          state.board = before;
          state.last = null;
          state.busy = false;
          render();
          refreshChrome();
        }, 850);
        return;
      }
      state.remaining = rem;
      state.turn = 'black';
      state.busy = true;
      render();
      refreshChrome();
      later(() => {
        const d = XQEngine.bestDefense(state.board, state.remaining);
        if (d) {
          state.board = XQEngine.make(state.board, d[0], d[1]);
          state.last = [d[0], d[1]];
        }
        state.turn = 'red';
        state.busy = false;
        render();
        refreshChrome();
      }, 300);
    }

    function squareFromEvent(e) {
      const rect = svgEl.getBoundingClientRect();
      if (!rect.width || !rect.height) return -1;
      const x = (e.clientX - rect.left) * (W / rect.width);
      const y = (e.clientY - rect.top) * (H / rect.height);
      const c = Math.round((x - M) / S), r = Math.round((y - M) / S);
      if (r < 0 || r > 9 || c < 0 || c > 8) return -1;
      if (Math.abs(x - X(c)) > S * 0.5 || Math.abs(y - Y(r)) > S * 0.5) return -1;
      return r * 9 + c;
    }

    svgEl.addEventListener('click', (e) => {
      if (state.busy) return;
      const i = squareFromEvent(e);
      if (i < 0) return;
      if (state.done) return;
      const b = state.board;
      if (state.selected >= 0 && state.legal.indexOf(i) >= 0) {
        tryRedMove(state.selected, i);
        return;
      }
      if (XQEngine.side(b[i]) === 1) {
        if (state.selected === i) { state.selected = -1; state.legal = []; }
        else { state.selected = i; state.legal = redMovesFrom(i); }
        state.hint = null;
        render();
        return;
      }
      state.selected = -1;
      state.legal = [];
      render();
    });

    function hint() {
      if (state.busy) return;
      if (state.done) { setBanner('本题已完成，点「下一题」继续', 'info'); return; }
      const m = XQEngine.bestWinningMove(state.board, state.remaining);
      if (!m) return;
      state.hint = m;
      state.selected = -1;
      state.legal = [];
      render();
      setBanner('提示：走 ' + (XQ_NAMES[state.board[m[0]]] || '') + ' 到标记处', 'info');
    }

    function showSolution() {
      if (state.busy && !state.done) return;
      clearTimers();
      state.token++;
      state.board = state.start;
      state.remaining = puzzle().n;
      state.turn = 'red';
      state.selected = -1;
      state.legal = [];
      state.last = null;
      state.hint = null;
      state.done = false;
      state.busy = true;
      setBanner('答案演示中…', 'info', true);
      render();
      refreshChrome();
      const step = () => {
        const m = XQEngine.bestWinningMove(state.board, state.remaining);
        if (!m) { finish(true); return; }
        state.board = XQEngine.make(state.board, m[0], m[1]);
        state.last = [m[0], m[1]];
        render();
        const reps = XQEngine.legalMoves(state.board, -1);
        if (!reps.length) { later(() => finish(true), 500); return; }
        state.remaining--;
        later(() => {
          const d = XQEngine.bestDefense(state.board, state.remaining);
          if (d) {
            state.board = XQEngine.make(state.board, d[0], d[1]);
            state.last = [d[0], d[1]];
          }
          render();
          later(step, 750);
        }, 650);
      };
      later(step, 600);
    }

    function next() {
      loadPuzzle(state.index + 1);
    }

    function reset() {
      loadPuzzle(state.index);
    }

    loadProgress();
    state.start = puzzle().rows.join('');
    state.board = state.start;
    state.remaining = puzzle().n;

    return {
      root,
      layout,
      hint,
      showSolution,
      next,
      reset,
      statusInfo,
      pause() { /* keep state */ },
      debug: () => ({ board: state.board, remaining: state.remaining, turn: state.turn, done: state.done, index: state.index, busy: state.busy, selected: state.selected, legal: state.legal.slice(), S, W, H, M })
    };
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


    // ---- mode switcher: 国象 / 象棋 ----
    const seg = el('div', 'sdc-seg');
    seg.setAttribute('role', 'tablist');
    seg.setAttribute('aria-label', '切换棋类');
    const segIntl = el('button', 'sdc-seg-btn', '国象');
    const segXq = el('button', 'sdc-seg-btn', '象棋');
    for (const b of [segIntl, segXq]) { b.type = 'button'; b.setAttribute('role', 'tab'); }
    segIntl.setAttribute('title', '国际象棋残局（Lichess）');
    segXq.setAttribute('title', '中国象棋残局');
    seg.append(segIntl, segXq);
    topBar.insertBefore(seg, metaBtn);

    let chessMode = xqStore(XQ_MODE_KEY) === 'xq' ? 'xq' : 'intl';
    let xq = null;

    function ensureXq() {
      if (xq) return xq;
      xq = createXiangqi({ onXiangqiStatus: () => { if (chessMode === 'xq') paintXqStatus(); } });
      document.body.append(xq.root);
      window.__sdXiangqi = xq;
      return xq;
    }

    function paintXqStatus() {
      if (!xq) return;
      const info = xq.statusInfo();
      dot.className = 'sdc-dot';
      topBar.classList.remove('is-good', 'is-fail', 'is-done');
      if (info.kind === 'done') { dot.classList.add('is-done'); topBar.classList.add('is-done'); }
      else if (info.kind === 'viewed') { dot.classList.add('is-viewed'); topBar.classList.add('is-done'); }
      else if (info.kind === 'black') dot.classList.add('is-black');
      else if (info.kind === 'fail') { dot.classList.add('is-fail'); topBar.classList.add('is-fail'); }
      else dot.classList.add('is-red');
      statusText.textContent = info.text;
      const narrow = (window.innerWidth || 300) <= 260;
      metaLabel.textContent = narrow ? (info.n + '步杀') : (info.n + '步杀 · ' + (info.index + 1) + '/' + info.total);
      metaBtn.setAttribute('title', info.name + ' · ' + info.n + '步杀');
      hintBtn.disabled = info.done;
      solBtn.disabled = false;
      solLabel.textContent = info.done ? '重来' : '答案';
      solBtn.setAttribute('aria-label', info.done ? '重来本题' : '查看答案');
      nextBtn.classList.toggle('is-primary', info.done);
    }

    function applyMode() {
      const isXq = chessMode === 'xq';
      const html = document.documentElement;
      html.classList.toggle('sd-xq-mode', isXq);
      segIntl.classList.toggle('is-active', !isXq);
      segXq.classList.toggle('is-active', isXq);
      segIntl.setAttribute('aria-selected', String(!isXq));
      segXq.setAttribute('aria-selected', String(isXq));
      if (isXq) {
        ensureXq();
        xq.layout();
        paintXqStatus();
      } else {
        hintBtn.disabled = false;
        solBtn.disabled = false;
        metaBtn.setAttribute('title', '在浏览器中打开此题');
        updateUI();
        window.scrollTo(0, 0);
        scheduleBoardSync(true);
        setTimeout(() => { syncBoardSize(true); window.dispatchEvent(new Event('resize')); }, 80);
        setTimeout(() => { syncBoardSize(true); window.dispatchEvent(new Event('resize')); }, 260);
      }
    }

    function setMode(mode) {
      if (mode === chessMode) return;
      chessMode = mode;
      xqStore(XQ_MODE_KEY, mode);
      applyMode();
    }
    segIntl.addEventListener('click', () => setMode('intl'));
    segXq.addEventListener('click', () => setMode('xq'));

    metaBtn.addEventListener('click', (e) => {
      if (chessMode === 'xq') { e.stopImmediatePropagation(); }
    }, true);

    for (const [btn, fn] of [[hintBtn, 'hint'], [solBtn, 'sol'], [nextBtn, 'next']]) {
      btn.addEventListener('click', (e) => {
        if (chessMode !== 'xq' || !xq) return;
        e.stopImmediatePropagation();
        if (fn === 'hint') xq.hint();
        else if (fn === 'next') xq.next();
        else if (xq.statusInfo().done) xq.reset();
        else xq.showSolution();
      }, true);
    }

    window.addEventListener('resize', () => {
      if (chessMode === 'xq' && xq && document.documentElement.classList.contains('sd-chess-mini')) xq.layout();
      if (chessMode === 'xq') paintXqStatus();
    });


    let currentState = readState();
    lastPuzzleId = currentState.puzzleId;

    function updateUI() {
      if (chessMode === 'xq') { paintXqStatus(); return; }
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
    applyMode();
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

html.sd-chess-mini body > :not(#main-wrap):not(#sd-chess-top):not(#sd-chess-bot):not(#sd-xq) {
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


/* ---------- mode switcher ---------- */
#sd-chess-top .sdc-seg {
  display: inline-flex;
  align-items: center;
  flex: none;
  height: 24px;
  padding: 2px;
  border-radius: 8px;
  background: rgba(28, 24, 20, 0.07);
  box-sizing: border-box;
  gap: 1px;
}
#sd-chess-top .sdc-seg-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  height: 20px;
  padding: 0 8px;
  border-radius: 6px;
  font-size: 11px;
  font-weight: 600;
  color: var(--sdc-sub, #6e6e73);
  white-space: nowrap;
  line-height: 1;
}
#sd-chess-top .sdc-seg-btn.is-active {
  background: var(--sdc-btn-hover, #ffffff);
  color: var(--sdc-text, #1d1d1f);
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.12), 0 0 0 0.5px rgba(0, 0, 0, 0.04);
}
.sdc-dot.is-red {
  background: radial-gradient(circle at 35% 30%, #ff7a6b, #d93025);
  border: 1.5px solid rgba(160, 30, 20, 0.35);
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.14);
}
html.sd-chess-original #sd-chess-top .sdc-seg {
  display: none;
}

/* ---------- Xiangqi ---------- */
#sd-xq {
  display: none;
  position: fixed;
  top: 38px;
  bottom: 40px;
  left: 0;
  right: 0;
  align-items: center;
  justify-content: center;
  z-index: 20;
  overflow: hidden;
  user-select: none;
  -webkit-user-select: none;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif;
}
html.sd-chess-mini.sd-xq-mode #sd-xq {
  display: flex;
}
html.sd-chess-mini.sd-xq-mode #main-wrap {
  display: none !important;
}
.xq-board {
  position: relative;
  border-radius: 9px;
  overflow: hidden;
  box-shadow: var(--sdc-board-shadow);
  border: 1px solid rgba(92, 58, 26, 0.28);
  box-sizing: content-box;
  background: #edc98f;
}
.xq-svg {
  display: block;
  cursor: pointer;
  background:
    radial-gradient(120% 90% at 50% 0%, #f6ddb0 0%, #efd09c 55%, #e6c189 100%);
}
.xq-line, .xq-frame {
  stroke: #7a4f26;
  stroke-width: 1;
  fill: none;
  opacity: 0.82;
}
.xq-frame {
  stroke-width: 1.6;
  opacity: 0.9;
}
.xq-river.is-covered {
  opacity: 0.22;
}
.xq-star {
  stroke: #7a4f26;
  stroke-width: 0.9;
  fill: none;
  opacity: 0.75;
}
.xq-river {
  fill: #7a4f26;
  opacity: 0.78;
  font-family: "Kaiti SC", "STKaiti", "KaiTi", "Noto Serif CJK SC", serif;
  font-weight: 600;
  letter-spacing: 0.08em;
}
.xq-shadow {
  fill: rgba(60, 35, 10, 0.22);
}
.xq-disc {
  stroke-width: 1;
}
.xq-ring {
  fill: none;
  stroke-width: 0.8;
  opacity: 0.55;
}
.xq-char {
  font-family: "Kaiti SC", "STKaiti", "KaiTi", "Songti SC", "Noto Serif CJK SC", serif;
  font-weight: 700;
  pointer-events: none;
}
.xq-piece.is-red .xq-disc {
  fill: #fdf3dc;
  stroke: #c8452f;
}
.xq-piece.is-red .xq-ring {
  stroke: #d9604a;
}
.xq-piece.is-red .xq-char {
  fill: #c8321f;
}
.xq-piece.is-black .xq-disc {
  fill: #fbf1da;
  stroke: #3b3630;
}
.xq-piece.is-black .xq-ring {
  stroke: #5a534b;
}
.xq-piece.is-black .xq-char {
  fill: #26221e;
}
.xq-piece.is-selected .xq-disc {
  stroke-width: 2.2;
}
.xq-piece.is-selected.is-red .xq-disc {
  fill: #fff1c9;
  stroke: #e0533a;
}
.xq-piece.is-selected.is-black .xq-disc {
  stroke: #1d6fd1;
}
.xq-lastmove {
  fill: rgba(64, 156, 255, 0.22);
  stroke: rgba(40, 120, 220, 0.55);
  stroke-width: 1;
}
.xq-dot {
  fill: rgba(52, 140, 60, 0.78);
  pointer-events: none;
}
.xq-capture {
  fill: none;
  stroke: rgba(214, 60, 40, 0.85);
  stroke-width: 2;
  pointer-events: none;
}
.xq-hintmark {
  fill: none;
  stroke: #f59e0b;
  stroke-width: 2.2;
  stroke-linecap: round;
}
.xq-hintto {
  fill: rgba(245, 158, 11, 0.20);
  stroke: #f59e0b;
  stroke-width: 2;
  stroke-dasharray: 3 2;
}
.xq-checkring {
  fill: none;
  stroke: #ff3b30;
  stroke-width: 2.2;
}
.xq-banner {
  position: absolute;
  left: 50%;
  bottom: 6px;
  transform: translate(-50%, 6px);
  opacity: 0;
  pointer-events: none;
  transition: opacity 0.18s ease, transform 0.18s ease;
  padding: 4px 11px;
  border-radius: 999px;
  background: rgba(30, 26, 22, 0.86);
  color: #fff;
  font-size: 11.5px;
  font-weight: 600;
  white-space: nowrap;
  box-shadow: 0 4px 14px rgba(0, 0, 0, 0.22);
  z-index: 3;
}
.xq-banner.is-show {
  opacity: 1;
  transform: translate(-50%, 0);
}
.xq-banner.is-win {
  background: linear-gradient(145deg, #3ccf63, #23a847);
}
.xq-banner.is-warn {
  background: rgba(200, 62, 40, 0.92);
}
.xq-banner.is-viewed {
  background: rgba(214, 132, 10, 0.94);
}

@media (prefers-color-scheme: dark) {
  #sd-chess-top .sdc-seg {
    background: rgba(255, 255, 255, 0.09);
  }
  #sd-chess-top .sdc-seg-btn.is-active {
    background: rgba(92, 92, 100, 0.98);
    color: #ffffff;
    box-shadow: 0 1px 2px rgba(0, 0, 0, 0.4);
  }
  .xq-board {
    border-color: rgba(255, 255, 255, 0.12);
    background: #3a2e26;
  }
  .xq-svg {
    background: radial-gradient(120% 90% at 50% 0%, #4a3a2e 0%, #3e3128 55%, #342920 100%);
  }
  .xq-line, .xq-frame {
    stroke: #d8b98a;
    opacity: 0.62;
  }
  .xq-star {
    stroke: #d8b98a;
    opacity: 0.55;
  }
  .xq-river {
    fill: #e2c69a;
    opacity: 0.72;
  }
  .xq-shadow {
    fill: rgba(0, 0, 0, 0.38);
  }
  .xq-piece.is-red .xq-disc {
    fill: #f8ead0;
    stroke: #ff6a52;
  }
  .xq-piece.is-red .xq-ring {
    stroke: #e0604a;
  }
  .xq-piece.is-red .xq-char {
    fill: #d22f1c;
  }
  .xq-piece.is-black .xq-disc {
    fill: #e9e2d3;
    stroke: #2a2622;
  }
  .xq-piece.is-black .xq-ring {
    stroke: #4c4640;
  }
  .xq-piece.is-black .xq-char {
    fill: #1f1c19;
  }
  .xq-dot {
    fill: rgba(92, 214, 104, 0.88);
  }
  .xq-lastmove {
    fill: rgba(90, 170, 255, 0.26);
    stroke: rgba(110, 180, 255, 0.6);
  }
}

@media (max-width: 265px) {
  #sd-chess-top .sdc-seg-btn {
    padding: 0 6px;
    font-size: 10.5px;
  }
  #sd-chess-top .sdc-meta {
    padding: 0 5px;
  }
  .xq-banner {
    font-size: 10.5px;
    padding: 3px 9px;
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
