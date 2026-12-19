// ==UserScript==
// @name Gmail 邮件雷达
// @description 未读验证码置顶一键复制，VIP 重要邮件高亮提醒
// @version 1.0.0
// @url https://mail.google.com/mail/u/0/#inbox
// @match https://mail.google.com/mail/*
// @run-at document-end
// @grant none
// ==/UserScript==
(() => {
  'use strict';

  var ROOT_ID = 'sd-gmail-radar';
  var FAB_ID = 'sd-gmail-radar-fab';
  var STYLE_ID = 'sd-gmail-radar-style';
  var VIP_KEY = 'sd-gmail-radar-vip';
  var MODE_KEY = 'sd-gmail-radar-mode';
  var FILTER_KEY = 'sd-gmail-radar-filter';

  if (document.getElementById(ROOT_ID) || document.getElementById(FAB_ID)) return;

  var CODE_HINT = /验证码|校验码|动态码|安全码|登录码|确认码|\b(?:verification\s*code|security\s*code|one[-\s]?time(?:\s*(?:pass(?:word|code)?|code|pin))?|otp|passcode|login\s*code|access\s*code|auth(?:entication)?\s*code|2fa|two[-\s]?factor)\b/i;
  var CODE_NEAR = /(?:(验证码|校验码|动态码|安全码|登录码|确认码)|\b(verification\s+code|security\s+code|login\s+code|access\s+code|auth(?:entication)?\s+code|one[-\s]?time(?:\s+(?:pass(?:word|code)?|code|pin))?|otp|passcode|2fa\s+code|code|pin)\b)\s*(?:[:：]|\bis\b|是为|为|是)?\s*([0-9]{4,8})\b|\b([0-9]{4,8})\s*(?:是您的|为您的)?(?:验证码|校验码|动态码|安全码|登录码|确认码)/gi;
  var NON_CODE_PREFIX = /(?:^|[\s(\[{\/,:;\-])(?:zip|postal|post|promo|coupon|discount|error|status|area|referral|bar|country|currency|hs|swift|sort|routing|tracking|order|invoice|confirmation|exit|return|http|gift|voucher|invite)\s*[-_]?\s*$/i;
  var CODE_LOOSE = /\b([0-9]{4,8})\b/g;
  var YEAR_RE = /^(?:202[0-9])$/;

  var viewMode = loadMode();
  var filter = loadFilter();
  var vipKeywords = loadVip();
  var settingsOpen = false;
  var debounceTimer = 0;
  var lastFingerprint = '';
  var observer = null;
  var bootTimer = 0;
  var bootTries = 0;

  function el(tag, props, children) {
    var node = document.createElement(tag);
    if (props) {
      Object.keys(props).forEach(function (k) {
        var v = props[k];
        if (v == null || v === false) return;
        if (k === 'text') node.textContent = v;
        else if (k === 'className') node.className = v;
        else if (k === 'dataset') {
          Object.keys(v).forEach(function (dk) { node.dataset[dk] = String(v[dk]); });
        } else if (k.indexOf('on') === 0 && typeof v === 'function') {
          node.addEventListener(k.slice(2).toLowerCase(), v);
        } else if (k === 'style' && typeof v === 'object') {
          Object.assign(node.style, v);
        } else {
          node.setAttribute(k, v === true ? '' : String(v));
        }
      });
    }
    if (children) {
      children.forEach(function (child) {
        if (child == null || child === false) return;
        node.append(typeof child === 'string' ? document.createTextNode(child) : child);
      });
    }
    return node;
  }

  function loadVip() {
    try {
      var raw = localStorage.getItem(VIP_KEY);
      var parsed = raw ? JSON.parse(raw) : [];
      return Array.isArray(parsed)
        ? parsed.map(function (x) { return String(x || '').trim(); }).filter(Boolean).slice(0, 40)
        : [];
    } catch (e) {
      return [];
    }
  }

  function saveVip(list) {
    vipKeywords = list;
    try { localStorage.setItem(VIP_KEY, JSON.stringify(list)); } catch (e) {}
  }

  function loadMode() {
    try { return localStorage.getItem(MODE_KEY) === 'native' ? 'native' : 'radar'; }
    catch (e) { return 'radar'; }
  }

  function saveMode(mode) {
    viewMode = mode;
    try { localStorage.setItem(MODE_KEY, mode); } catch (e) {}
  }

  function loadFilter() {
    try {
      var v = localStorage.getItem(FILTER_KEY);
      return v === 'code' || v === 'vip' || v === 'unread' || v === 'all' ? v : 'all';
    } catch (e) { return 'all'; }
  }

  function saveFilter(next) {
    filter = next;
    try { localStorage.setItem(FILTER_KEY, next); } catch (e) {}
  }

  function isVisible(node) {
    if (!node) return false;
    var style = window.getComputedStyle(node);
    if (style.display === 'none' || style.visibility === 'hidden' || style.opacity === '0') return false;
    var rect = node.getBoundingClientRect();
    return rect.width > 0 && rect.height > 0;
  }

  function withGmailLayout(fn) {
    var had = document.body && document.body.classList.contains('sd-gr-active');
    if (had) document.body.classList.remove('sd-gr-active');
    try {
      return fn();
    } finally {
      if (had) document.body.classList.add('sd-gr-active');
    }
  }

  function isComposeOrAuthSurface() {
    var auth = document.querySelector('form[action*="ServiceLogin"], #identifierId, input[name="password"]');
    if (auth && isVisible(auth)) return true;
    var hash = location.hash || '';
    if (/compose=|view=cm/.test(hash)) return true;
    if (/\/(settings|chat|spaces|calls|meet)/i.test(hash)) return true;
    return false;
  }

  function isSingleMailHash(hash) {
    return /^#(?:inbox|all|sent|starred|imp|snoozed|drafts|trash|spam|label\/[^/]+|category\/[^/]+|search\/[^/]+)\/[A-Za-z0-9_-]+/i.test(hash || '');
  }

  function isInboxListView() {
    var hash = location.hash || '';
    if (isSingleMailHash(hash)) return false;
    var rows = document.querySelectorAll('tr.zA');
    if (!rows.length) return false;
    return withGmailLayout(function () {
      if (isComposeOrAuthSurface()) return false;
      var details = document.querySelectorAll('[role="main"] [data-message-id], [role="main"] .adn, .nH.if .h7, .adn.ads .ii');
      for (var i = 0; i < details.length; i++) {
        if (isVisible(details[i])) return false;
      }
      var tables = document.querySelectorAll('table.F.cf.zt, div[role="main"] table.F');
      if (!tables.length) return false;
      for (var j = 0; j < tables.length; j++) {
        if (isVisible(tables[j])) return true;
      }
      return false;
    });
  }

  function textOf(node) {
    return (node && node.textContent ? node.textContent : '').replace(/\s+/g, ' ').trim();
  }

  function pickSender(row) {
    var candidates = [
      row.querySelector('.yW span[email]'),
      row.querySelector('.zF[email]'),
      row.querySelector('.yP[email]'),
      row.querySelector('.bA4 span[email]'),
      row.querySelector('.yW .zF'),
      row.querySelector('.yW .yP'),
      row.querySelector('.yW span')
    ];
    for (var i = 0; i < candidates.length; i++) {
      var c = candidates[i];
      if (!c) continue;
      var email = c.getAttribute('email') || '';
      var name = c.getAttribute('name') || textOf(c);
      if (email || name) {
        return {
          email: email || '',
          name: (name || email || '未知发件人').replace(/^[\s,]+|[\s,]+$/g, '') || email || '未知发件人'
        };
      }
    }
    return { email: '', name: '未知发件人' };
  }

  function pickSubject(row) {
    var bog = row.querySelector('.bog');
    if (bog) return textOf(bog);
    var y6 = row.querySelector('.y6 span:not(.y2)');
    if (y6) return textOf(y6);
    var aria = row.getAttribute('aria-label');
    return aria ? aria.split(',')[0].trim() : '(无主题)';
  }

  function pickSnippet(row) {
    var y2 = row.querySelector('.y2');
    if (!y2) return '';
    return textOf(y2).replace(/^[\s\-–—·|]+/, '');
  }

  function pickTime(row) {
    var titled = row.querySelector('.xW span[title], span[title].xW, td.xW span[title]');
    if (titled) {
      var title = titled.getAttribute('title') || '';
      var short = textOf(titled);
      return short || title;
    }
    return textOf(row.querySelector('.xW, td.xW'));
  }

  function accountBase() {
    var m = (location.pathname || '').match(/^\/mail\/u\/\d+\//);
    return 'https://mail.google.com' + (m ? m[0] : '/mail/u/0/');
  }

  function cleanThreadId(raw) {
    if (!raw) return '';
    var s = String(raw).trim();
    if (!s || s.charAt(0) === ':') return '';
    if (s.charAt(0) === '#') s = s.slice(1);
    if (/^thread-[fa]:/i.test(s)) return '';
    return /^[A-Za-z0-9_-]+$/.test(s) ? s : '';
  }

  function pickAttrFromRow(row, attr) {
    var direct = row.getAttribute(attr);
    if (direct) return direct;
    var child = row.querySelector('[' + attr + ']');
    return child ? child.getAttribute(attr) : '';
  }

  function pickThreadId(row) {
    var attrs = ['data-legacy-thread-id', 'data-thread-id', 'data-legacy-last-message-id'];
    for (var i = 0; i < attrs.length; i++) {
      var id = cleanThreadId(pickAttrFromRow(row, attrs[i]));
      if (id) return id;
    }
    return cleanThreadId(row.id);
  }

  function safeGmailUrl(href) {
    if (!href) return null;
    try {
      var u = new URL(href, location.href);
      if (!/^https?:$/.test(u.protocol) || u.username || u.password) return null;
      if (u.hostname !== 'mail.google.com') return null;
      return u.href;
    } catch (e) {
      return null;
    }
  }

  function pickHref(row, threadId) {
    var link = row.querySelector('a[href*="#inbox/"], a[href*="#all/"], a[href*="#label/"]');
    var fromLink = safeGmailUrl(link && link.href);
    if (fromLink) return fromLink;
    if (threadId && /^[A-Za-z0-9_-]+$/.test(threadId)) {
      return accountBase() + '#inbox/' + encodeURIComponent(threadId);
    }
    return accountBase() + '#inbox';
  }

  function isVipMail(sender, subject) {
    if (!vipKeywords.length) return false;
    var hay = (sender.name + ' ' + sender.email + ' ' + subject).toLowerCase();
    return vipKeywords.some(function (k) { return hay.indexOf(String(k).toLowerCase()) !== -1; });
  }

  function looksLikeFalsePositive(code, context, idx) {
    if (YEAR_RE.test(code)) return true;
    var pos = typeof idx === 'number' && idx >= 0 ? idx : context.indexOf(code);
    var before = pos >= 0 ? context.slice(Math.max(0, pos - 18), pos) : '';
    var after = pos >= 0 ? context.slice(pos + code.length, pos + code.length + 18) : '';
    // 金额：$1234 / ¥1234 / USD 1234 / 1234元 / 1234.00
    if (/(?:¥|￥|\$|€|£|\b(?:USD|CNY|RMB|EUR|GBP))\s*$/i.test(before)) return true;
    if (/^\s*(?:\.\d{1,2}\b|元|(?:USD|CNY|RMB|EUR|GBP)\b)/i.test(after)) return true;
    // 日期：2026-12-18 / 12/18/2026 / 2026.12.18
    if (/(?:^|[^\d])\d{1,4}[\/.\-]$/.test(before) || /^[\/.\-]\d{1,4}(?:[^\d]|$)/.test(after)) return true;
    // 电话段或连字符号段（如 400-1234-5678）
    if (/\d[-+]$/.test(before) || /^[-+]\d/.test(after)) return true;
    // 电话 / 订单 / 邮编 / 优惠码 / 错误码等非验证码前缀
    if (/(?:tel|phone|fax|ext|call|\+|订单号?|单号|运单号?|快递|order|invoice|tracking|shipment|zip|postal|postcode|promo|coupon|discount|error|status|area|ref(?:erence)?|ticket|case)\s*[#:：\-]?\s*$/i.test(before)) return true;
    return false;
  }

  function extractCode(subject, snippet) {
    var context = (subject + ' ' + snippet).replace(/\u00a0/g, ' ');
    if (!context.trim()) return null;
    CODE_NEAR.lastIndex = 0;
    var near;
    while ((near = CODE_NEAR.exec(context))) {
      var enKw = near[2] || '';
      var codeNear = near[3] || near[4];
      if (!codeNear) continue;
      if (enKw) {
        var beforeKw = context.slice(Math.max(0, near.index - 24), near.index);
        if (NON_CODE_PREFIX.test(beforeKw)) continue;
      }
      var codeIdx = near.index + near[0].lastIndexOf(codeNear);
      if (!looksLikeFalsePositive(codeNear, context, codeIdx)) return codeNear;
    }
    if (!CODE_HINT.test(context)) return null;
    var best = null;
    CODE_LOOSE.lastIndex = 0;
    var m;
    while ((m = CODE_LOOSE.exec(context))) {
      var code = m[1];
      var idx = m.index;
      if (looksLikeFalsePositive(code, context, idx)) continue;
      var windowText = context.slice(Math.max(0, idx - 36), idx + code.length + 36);
      if (!CODE_HINT.test(windowText)) continue;
      var beforeLoose = context.slice(Math.max(0, idx - 24), idx);
      if (NON_CODE_PREFIX.test(beforeLoose)) continue;
      var score = 4 +
        (code.length === 6 ? 3 : (code.length === 4 || code.length === 8 ? 2 : 1)) +
        (/验证码|\botp\b|\bcode\b/i.test(windowText) ? 2 : 0);
      if (!best || score > best.score) best = { code: code, score: score };
    }
    return best ? best.code : null;
  }

  function collectMails() {
    var rows = Array.prototype.slice.call(document.querySelectorAll('tr.zA'));
    return rows.map(function (row) {
      var unread = row.classList.contains('zE');
      var sender = pickSender(row);
      var subject = pickSubject(row) || '(无主题)';
      var snippet = pickSnippet(row);
      var time = pickTime(row);
      var threadId = pickThreadId(row);
      var href = pickHref(row, threadId);
      var code = extractCode(subject, snippet);
      var vip = isVipMail(sender, subject);
      return { unread: unread, sender: sender, subject: subject, snippet: snippet, time: time, threadId: threadId, href: href, code: code, vip: vip, row: row };
    });
  }

  function openExternal(url, event) {
    if (event) { event.preventDefault(); event.stopPropagation(); }
    var safe = safeGmailUrl(url);
    if (!safe) return;
    try {
      if (window.SpicyDog && typeof window.SpicyDog.openInBrowser === 'function') {
        window.SpicyDog.openInBrowser(safe);
        return;
      }
    } catch (e) {}
    window.open(safe, '_blank', 'noopener');
  }

  function copyText(text) {
    return new Promise(function (resolve) {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(function () { resolve(true); }).catch(function () {
          resolve(fallbackCopy(text));
        });
      } else {
        resolve(fallbackCopy(text));
      }
    });
  }

  function fallbackCopy(text) {
    try {
      var ta = el('textarea', { style: { position: 'fixed', left: '-9999px', top: '0', opacity: '0' } });
      ta.value = text;
      document.body.append(ta);
      ta.focus();
      ta.select();
      var ok = document.execCommand('copy');
      ta.remove();
      return ok;
    } catch (e) { return false; }
  }

  function injectStyle() {
    if (document.getElementById(STYLE_ID)) return;
    var css = ''
      + 'body.sd-gr-active{margin:0!important;overflow:hidden!important;background:var(--sd-gr-bg)!important}'
      + 'body.sd-gr-active > :not(#' + ROOT_ID + '):not(#' + FAB_ID + '){display:none!important}'
      + 'body.sd-gr-native #' + ROOT_ID + '{display:none!important}'
      + ':root{'
      + '--sd-gr-bg:#f4f5f7;--sd-gr-card:#ffffff;--sd-gr-text:#1d1d1f;--sd-gr-muted:#6e6e73;'
      + '--sd-gr-line:rgba(60,60,67,.12);--sd-gr-accent:#1a73e8;--sd-gr-accent-soft:rgba(26,115,232,.12);'
      + '--sd-gr-vip:#c48a00;--sd-gr-vip-soft:rgba(196,138,0,.14);--sd-gr-code:#0b5;--sd-gr-code-soft:rgba(0,187,85,.12);'
      + '--sd-gr-chip:#ebecef;--sd-gr-shadow:0 10px 30px rgba(15,23,42,.08);'
      + '--sd-gr-mono:ui-monospace,SFMono-Regular,Menlo,Monaco,Consolas,monospace;'
      + '--sd-gr-sans:-apple-system,BlinkMacSystemFont,"SF Pro Text","Helvetica Neue","PingFang SC","Noto Sans SC",sans-serif}'
      + '@media (prefers-color-scheme: dark){:root{'
      + '--sd-gr-bg:#121316;--sd-gr-card:#1c1d21;--sd-gr-text:#f5f5f7;--sd-gr-muted:#a1a1a6;'
      + '--sd-gr-line:rgba(235,235,245,.12);--sd-gr-accent:#8ab4f8;--sd-gr-accent-soft:rgba(138,180,248,.16);'
      + '--sd-gr-vip:#f5c451;--sd-gr-vip-soft:rgba(245,196,81,.16);--sd-gr-code:#3dd68c;--sd-gr-code-soft:rgba(61,214,140,.14);'
      + '--sd-gr-chip:#2a2b30;--sd-gr-shadow:0 12px 32px rgba(0,0,0,.35)}}'
      + '#' + ROOT_ID + '{box-sizing:border-box;position:fixed;inset:0;z-index:2147483000;display:flex;flex-direction:column;'
      + 'font:13px/1.45 var(--sd-gr-sans);color:var(--sd-gr-text);'
      + 'background:var(--sd-gr-bg);'
      + 'background:linear-gradient(180deg,var(--sd-gr-bg),color-mix(in srgb,var(--sd-gr-bg) 88%,#000 12%));'
      + 'padding:10px 10px 8px;overflow:hidden}'
      + '#' + ROOT_ID + ' *,#' + ROOT_ID + ' *::before,#' + ROOT_ID + ' *::after{box-sizing:border-box}'
      + '#' + ROOT_ID + ' .sd-gr-top{display:flex;align-items:center;gap:8px;flex-shrink:0;margin-bottom:8px}'
      + '#' + ROOT_ID + ' .sd-gr-brand{display:flex;align-items:center;gap:8px;min-width:0;flex:1}'
      + '#' + ROOT_ID + ' .sd-gr-mark{width:22px;height:22px;border-radius:7px;flex-shrink:0;display:grid;place-items:center;'
      + 'background:linear-gradient(145deg,#1a73e8,#0b57d0);color:#fff;font:700 11px/1 var(--sd-gr-sans);'
      + 'box-shadow:0 4px 10px rgba(26,115,232,.28)}'
      + '#' + ROOT_ID + ' .sd-gr-titles{min-width:0}'
      + '#' + ROOT_ID + ' .sd-gr-titles strong{display:block;font-size:13px;font-weight:700;letter-spacing:-.01em;'
      + 'white-space:nowrap;overflow:hidden;text-overflow:ellipsis}'
      + '#' + ROOT_ID + ' .sd-gr-titles span{display:block;font-size:11px;color:var(--sd-gr-muted);'
      + 'white-space:nowrap;overflow:hidden;text-overflow:ellipsis}'
      + '#' + ROOT_ID + ' .sd-gr-iconbtn{appearance:none;border:0;cursor:pointer;width:28px;height:28px;border-radius:9px;'
      + 'flex-shrink:0;display:grid;place-items:center;background:var(--sd-gr-card);color:var(--sd-gr-muted);'
      + 'box-shadow:inset 0 0 0 1px var(--sd-gr-line);transition:background .15s,color .15s,transform .12s}'
      + '#' + ROOT_ID + ' .sd-gr-iconbtn:hover{color:var(--sd-gr-text);transform:translateY(-1px)}'
      + '#' + ROOT_ID + ' .sd-gr-iconbtn[aria-pressed="true"]{background:var(--sd-gr-accent-soft);color:var(--sd-gr-accent)}'
      + '#' + ROOT_ID + ' .sd-gr-filters{display:flex;gap:6px;flex-wrap:wrap;flex-shrink:0;margin-bottom:8px}'
      + '#' + ROOT_ID + ' .sd-gr-chip{appearance:none;border:0;cursor:pointer;display:inline-flex;align-items:center;gap:5px;'
      + 'padding:5px 9px;border-radius:999px;background:var(--sd-gr-chip);color:var(--sd-gr-muted);'
      + 'font:600 11px/1 var(--sd-gr-sans);transition:background .15s,color .15s,box-shadow .15s}'
      + '#' + ROOT_ID + ' .sd-gr-chip[aria-selected="true"]{background:var(--sd-gr-accent);color:#fff;'
      + 'box-shadow:0 6px 14px rgba(26,115,232,.25)}'
      + '#' + ROOT_ID + ' .sd-gr-chip .sd-gr-badge{min-width:16px;height:16px;padding:0 4px;border-radius:999px;'
      + 'display:inline-grid;place-items:center;background:rgba(255,255,255,.22);font:700 10px/1 var(--sd-gr-mono)}'
      + '#' + ROOT_ID + ' .sd-gr-chip:not([aria-selected="true"]) .sd-gr-badge{background:rgba(0,0,0,.08);color:var(--sd-gr-text)}'
      + '@media (prefers-color-scheme: dark){#' + ROOT_ID + ' .sd-gr-chip:not([aria-selected="true"]) .sd-gr-badge{background:rgba(255,255,255,.1)}}'
      + '#' + ROOT_ID + ' .sd-gr-settings{display:none;flex-shrink:0;margin-bottom:8px;padding:10px;border-radius:14px;'
      + 'background:var(--sd-gr-card);box-shadow:var(--sd-gr-shadow), inset 0 0 0 1px var(--sd-gr-line)}'
      + '#' + ROOT_ID + ' .sd-gr-settings.open{display:block}'
      + '#' + ROOT_ID + ' .sd-gr-settings h3{margin:0 0 8px;font-size:12px;font-weight:700;color:var(--sd-gr-text)}'
      + '#' + ROOT_ID + ' .sd-gr-settings p{margin:0 0 8px;font-size:11px;color:var(--sd-gr-muted);line-height:1.4}'
      + '#' + ROOT_ID + ' .sd-gr-vip-form{display:flex;gap:6px}'
      + '#' + ROOT_ID + ' .sd-gr-vip-form input{flex:1;min-width:0;height:30px;border-radius:10px;border:0;padding:0 10px;'
      + 'background:var(--sd-gr-chip);color:var(--sd-gr-text);font:12px/1 var(--sd-gr-sans);outline:none;'
      + 'box-shadow:inset 0 0 0 1px var(--sd-gr-line)}'
      + '#' + ROOT_ID + ' .sd-gr-vip-form button{appearance:none;border:0;cursor:pointer;flex-shrink:0;height:30px;padding:0 10px;'
      + 'border-radius:10px;background:var(--sd-gr-accent);color:#fff;font:700 11px/1 var(--sd-gr-sans)}'
      + '#' + ROOT_ID + ' .sd-gr-vip-list{display:flex;flex-wrap:wrap;gap:6px;margin-top:8px}'
      + '#' + ROOT_ID + ' .sd-gr-vip-tag{display:inline-flex;align-items:center;gap:4px;max-width:100%;padding:4px 8px;'
      + 'border-radius:999px;background:var(--sd-gr-vip-soft);color:var(--sd-gr-vip);font:600 11px/1 var(--sd-gr-sans)}'
      + '#' + ROOT_ID + ' .sd-gr-vip-tag span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;max-width:140px}'
      + '#' + ROOT_ID + ' .sd-gr-vip-tag button{appearance:none;border:0;cursor:pointer;background:transparent;color:inherit;'
      + 'font:700 12px/1 var(--sd-gr-sans);padding:0;opacity:.75}'
      + '#' + ROOT_ID + ' .sd-gr-code-card{flex-shrink:0;margin-bottom:8px;padding:12px;border-radius:16px;'
      + 'background:var(--sd-gr-card);'
      + 'background:radial-gradient(120% 120% at 100% 0%, rgba(26,115,232,.18), transparent 55%),'
      + 'linear-gradient(160deg,var(--sd-gr-card),color-mix(in srgb,var(--sd-gr-card) 86%, var(--sd-gr-accent) 14%));'
      + 'box-shadow:var(--sd-gr-shadow), inset 0 0 0 1px var(--sd-gr-line)}'
      + '#' + ROOT_ID + ' .sd-gr-code-card .sd-gr-code-label{display:flex;align-items:center;justify-content:space-between;gap:8px;'
      + 'margin-bottom:6px;font-size:11px;color:var(--sd-gr-muted);font-weight:600}'
      + '#' + ROOT_ID + ' .sd-gr-code-card .sd-gr-code-pill{display:inline-flex;align-items:center;gap:4px;padding:3px 8px;'
      + 'border-radius:999px;background:var(--sd-gr-code-soft);color:var(--sd-gr-code);font-size:10px}'
      + '#' + ROOT_ID + ' .sd-gr-code-row{display:flex;align-items:center;gap:10px}'
      + '#' + ROOT_ID + ' .sd-gr-code-value{flex:1;min-width:0;font:700 28px/1.05 var(--sd-gr-mono);letter-spacing:.14em;'
      + 'color:var(--sd-gr-text);overflow-wrap:anywhere}'
      + '#' + ROOT_ID + ' .sd-gr-copy{appearance:none;border:0;cursor:pointer;flex-shrink:0;height:34px;padding:0 12px;'
      + 'border-radius:12px;background:var(--sd-gr-accent);color:#fff;font:700 12px/1 var(--sd-gr-sans);'
      + 'box-shadow:0 8px 18px rgba(26,115,232,.28);transition:background .15s,transform .12s}'
      + '#' + ROOT_ID + ' .sd-gr-copy:hover{transform:translateY(-1px)}'
      + '#' + ROOT_ID + ' .sd-gr-copy.copied{background:var(--sd-gr-code);box-shadow:0 8px 18px rgba(0,187,85,.25)}'
      + '#' + ROOT_ID + ' .sd-gr-code-meta{margin-top:8px;display:flex;flex-wrap:wrap;gap:6px 10px;font-size:11px;color:var(--sd-gr-muted)}'
      + '#' + ROOT_ID + ' .sd-gr-code-meta b{color:var(--sd-gr-text);font-weight:600}'
      + '#' + ROOT_ID + ' .sd-gr-list{flex:1;min-height:0;overflow:auto;padding-right:2px;display:flex;flex-direction:column;gap:6px;scrollbar-width:thin}'
      + '#' + ROOT_ID + ' .sd-gr-mail{appearance:none;border:0;cursor:pointer;text-align:left;width:100%;padding:10px 10px 10px 12px;'
      + 'border-radius:14px;background:var(--sd-gr-card);color:inherit;box-shadow:inset 0 0 0 1px var(--sd-gr-line);'
      + 'display:grid;grid-template-columns:1fr auto;gap:4px 8px;transition:transform .12s,box-shadow .15s;position:relative}'
      + '#' + ROOT_ID + ' .sd-gr-mail:hover{transform:translateY(-1px);box-shadow:var(--sd-gr-shadow), inset 0 0 0 1px var(--sd-gr-line)}'
      + '#' + ROOT_ID + ' .sd-gr-mail.unread .sd-gr-subject{font-weight:700}'
      + '#' + ROOT_ID + ' .sd-gr-mail.vip{box-shadow:inset 3px 0 0 var(--sd-gr-vip), inset 0 0 0 1px var(--sd-gr-line);'
      + 'background:linear-gradient(90deg,var(--sd-gr-vip-soft),transparent 42%), var(--sd-gr-card)}'
      + '#' + ROOT_ID + ' .sd-gr-mail .sd-gr-from{grid-column:1;min-width:0;display:flex;align-items:center;gap:5px;'
      + 'font-size:12px;font-weight:650;color:var(--sd-gr-text)}'
      + '#' + ROOT_ID + ' .sd-gr-mail .sd-gr-from span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}'
      + '#' + ROOT_ID + ' .sd-gr-star{color:var(--sd-gr-vip);flex-shrink:0;font-size:11px}'
      + '#' + ROOT_ID + ' .sd-gr-mail .sd-gr-time{grid-column:2;align-self:start;font-size:10px;color:var(--sd-gr-muted);white-space:nowrap}'
      + '#' + ROOT_ID + ' .sd-gr-mail .sd-gr-subject{grid-column:1 / -1;min-width:0;font-size:12px;color:var(--sd-gr-text);'
      + 'display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;overflow-wrap:anywhere}'
      + '#' + ROOT_ID + ' .sd-gr-mail .sd-gr-snippet{grid-column:1 / -1;min-width:0;font-size:11px;color:var(--sd-gr-muted);'
      + 'white-space:nowrap;overflow:hidden;text-overflow:ellipsis}'
      + '#' + ROOT_ID + ' .sd-gr-mail .sd-gr-tags{grid-column:1 / -1;display:flex;flex-wrap:wrap;gap:4px}'
      + '#' + ROOT_ID + ' .sd-gr-tag{display:inline-flex;align-items:center;gap:3px;padding:2px 7px;border-radius:999px;font:600 10px/1.2 var(--sd-gr-sans)}'
      + '#' + ROOT_ID + ' .sd-gr-tag.code{background:var(--sd-gr-code-soft);color:var(--sd-gr-code)}'
      + '#' + ROOT_ID + ' .sd-gr-tag.unread{background:var(--sd-gr-accent-soft);color:var(--sd-gr-accent)}'
      + '#' + ROOT_ID + ' .sd-gr-empty{flex:1;min-height:140px;display:grid;place-items:center;text-align:center;padding:18px 12px;'
      + 'border-radius:16px;background:var(--sd-gr-card);background:color-mix(in srgb,var(--sd-gr-card) 70%, transparent);box-shadow:inset 0 0 0 1px var(--sd-gr-line)}'
      + '#' + ROOT_ID + ' .sd-gr-content{flex:1;min-height:0;display:flex;flex-direction:column;overflow:hidden}'
      + '#' + ROOT_ID + ' .sd-gr-end{padding:10px 6px 4px;text-align:center;font-size:11px;color:var(--sd-gr-muted)}'
      + '#' + ROOT_ID + ' .sd-gr-empty .sd-gr-empty-ico{width:42px;height:42px;border-radius:14px;margin:0 auto 10px;display:grid;place-items:center;background:var(--sd-gr-chip);font-size:20px}'
      + '#' + ROOT_ID + ' .sd-gr-empty strong{display:block;font-size:13px;margin-bottom:4px}'
      + '#' + ROOT_ID + ' .sd-gr-empty span{font-size:11px;color:var(--sd-gr-muted)}'
      + '#' + ROOT_ID + ' .sd-gr-foot{flex-shrink:0;margin-top:8px;display:flex;align-items:center;justify-content:space-between;gap:8px;font-size:10px;color:var(--sd-gr-muted)}'
      + '#' + ROOT_ID + ' .sd-gr-linkbtn{appearance:none;border:0;cursor:pointer;background:transparent;color:var(--sd-gr-accent);font:600 11px/1 var(--sd-gr-sans);padding:0}'
      + '#' + FAB_ID + '{position:fixed;right:12px;bottom:12px;z-index:2147483001;appearance:none;border:0;cursor:pointer;'
      + 'height:34px;padding:0 12px;border-radius:999px;background:rgba(26,115,232,.95);color:#fff;'
      + 'font:700 12px/1 var(--sd-gr-sans);box-shadow:0 10px 24px rgba(26,115,232,.35);display:none;align-items:center;gap:6px}'
      + '#' + FAB_ID + '.sd-gr-fab-show{display:inline-flex}'
      + '@media (max-width: 260px){#' + ROOT_ID + '{padding:8px}'
      + '#' + ROOT_ID + ' .sd-gr-code-value{font-size:22px;letter-spacing:.1em}'
      + '#' + ROOT_ID + ' .sd-gr-titles strong{font-size:12px}'
      + '#' + ROOT_ID + ' .sd-gr-filters{gap:5px}'+ '#' + ROOT_ID + ' .sd-gr-chip{padding:4px 7px;font-size:10px}'+ '#' + ROOT_ID + ' .sd-gr-chip .sd-gr-badge{min-width:14px;height:14px;font-size:9px}'
      + '#' + ROOT_ID + ' .sd-gr-code-row{flex-wrap:wrap}'
      + '#' + ROOT_ID + ' .sd-gr-copy{width:100%}}';
    document.head.append(el('style', { id: STYLE_ID, text: css }));
  }

  function counts(mails) {
    return {
      all: mails.length,
      code: mails.filter(function (m) { return m.code; }).length,
      vip: mails.filter(function (m) { return m.vip; }).length,
      unread: mails.filter(function (m) { return m.unread; }).length
    };
  }

  function filtered(mails) {
    if (filter === 'code') return mails.filter(function (m) { return m.code; });
    if (filter === 'vip') return mails.filter(function (m) { return m.vip; });
    if (filter === 'unread') return mails.filter(function (m) { return m.unread; });
    return mails;
  }

  function topCodeMail(mails) {
    var unreadCoded = mails.find(function (m) { return m.unread && m.code; });
    if (unreadCoded) return unreadCoded;
    return mails.find(function (m) { return m.code; }) || null;
  }

  function emptyCopy() {
    if (filter === 'code') return { title: '暂无验证码', desc: '新验证码邮件会自动置顶' };
    if (filter === 'vip') return { title: '暂无 VIP 邮件', desc: '在设置里添加发件人或邮箱关键词' };
    if (filter === 'unread') return { title: '没有未读邮件', desc: '收件箱很安静，歇一会儿吧' };
    return { title: '收件箱很安静', desc: '新邮件到达后会立刻出现在这里' };
  }

  function ensureFab() {
    var fab = document.getElementById(FAB_ID);
    if (!fab) {
      fab = el('button', {
        id: FAB_ID,
        type: 'button',
        title: '回到雷达',
        onClick: function () { setMode('radar'); }
      }, ['📡 回到雷达']);
      document.body.append(fab);
    }
    return fab;
  }

  function setMode(mode) {
    saveMode(mode);
    applyChrome();
    if (mode === 'radar') render(true);
  }

  function applyChrome() {
    injectStyle();
    var fab = ensureFab();
    var inInbox = isInboxListView();
    var active = viewMode === 'radar' && inInbox;
    var showFab = viewMode === 'native' && inInbox;
    document.body.classList.toggle('sd-gr-active', active);
    document.body.classList.toggle('sd-gr-native', showFab);
    fab.classList.toggle('sd-gr-fab-show', showFab);
    var root = document.getElementById(ROOT_ID);
    if (root) root.style.display = active ? 'flex' : 'none';
  }

  function renderSettings(container) {
    container.replaceChildren();
    container.append(el('h3', { text: 'VIP 发件人' }));
    container.append(el('p', { text: '匹配邮箱或发件人名称（本地保存，不上传）。' }));
    var input = el('input', {
      type: 'text',
      placeholder: '如 boss@corp.com / 人事',
      maxlength: '64',
      'aria-label': 'VIP 关键词'
    });
    var addBtn = el('button', {
      type: 'button',
      text: '添加',
      onClick: function () {
        var value = input.value.trim();
        if (!value) return;
        if (vipKeywords.some(function (k) { return k.toLowerCase() === value.toLowerCase(); })) {
          input.value = '';
          return;
        }
        saveVip([value].concat(vipKeywords).slice(0, 40));
        input.value = '';
        render(true);
      }
    });
    input.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') { e.preventDefault(); addBtn.click(); }
    });
    container.append(el('div', { className: 'sd-gr-vip-form' }, [input, addBtn]));
    var list = el('div', { className: 'sd-gr-vip-list' });
    if (!vipKeywords.length) {
      list.append(el('span', { style: { fontSize: '11px', color: 'var(--sd-gr-muted)' }, text: '尚未添加 VIP' }));
    } else {
      vipKeywords.forEach(function (keyword) {
        list.append(el('div', { className: 'sd-gr-vip-tag' }, [
          el('span', { text: keyword }),
          el('button', {
            type: 'button',
            title: '移除',
            text: '×',
            onClick: function () {
              saveVip(vipKeywords.filter(function (k) { return k !== keyword; }));
              render(true);
            }
          })
        ]));
      });
    }
    container.append(list);
  }

  function renderCodeCard(mail) {
    var card = el('section', { className: 'sd-gr-code-card', 'aria-label': '验证码' });
    card.append(el('div', { className: 'sd-gr-code-label' }, [
      el('span', { text: '验证码置顶' }),
      el('span', { className: 'sd-gr-code-pill', text: mail.unread ? '未读 · OTP' : 'OTP' })
    ]));
    var copyBtn = el('button', {
      type: 'button',
      className: 'sd-gr-copy',
      text: '复制',
      onClick: function (e) {
        e.preventDefault();
        e.stopPropagation();
        copyText(mail.code).then(function (ok) {
          copyBtn.textContent = ok ? '✓ 已复制' : '复制失败';
          copyBtn.classList.toggle('copied', !!ok);
          setTimeout(function () {
            copyBtn.textContent = '复制';
            copyBtn.classList.remove('copied');
          }, 1600);
        });
      }
    });
    card.append(el('div', { className: 'sd-gr-code-row' }, [
      el('div', { className: 'sd-gr-code-value', text: mail.code }),
      copyBtn
    ]));
    card.append(el('div', { className: 'sd-gr-code-meta' }, [
      el('span', {}, [el('b', { text: mail.sender.name })]),
      el('span', { text: mail.time || '' }),
      el('span', { text: mail.subject })
    ]));
    card.addEventListener('click', function (e) {
      if (e.target.closest('.sd-gr-copy')) return;
      openExternal(mail.href, e);
    });
    return card;
  }

  function renderMailRow(mail) {
    var btn = el('button', {
      type: 'button',
      className: 'sd-gr-mail' + (mail.unread ? ' unread' : '') + (mail.vip ? ' vip' : ''),
      onClick: function (e) { openExternal(mail.href, e); }
    });
    var from = el('div', { className: 'sd-gr-from' });
    if (mail.vip) from.append(el('span', { className: 'sd-gr-star', text: '★' }));
    from.append(el('span', { text: mail.sender.name }));
    btn.append(from);
    btn.append(el('div', { className: 'sd-gr-time', text: mail.time || '' }));
    btn.append(el('div', { className: 'sd-gr-subject', text: mail.subject }));
    if (mail.snippet) btn.append(el('div', { className: 'sd-gr-snippet', text: mail.snippet }));
    var tags = el('div', { className: 'sd-gr-tags' });
    if (mail.code) tags.append(el('span', { className: 'sd-gr-tag code', text: '验证码 ' + mail.code }));
    if (mail.unread) tags.append(el('span', { className: 'sd-gr-tag unread', text: '未读' }));
    if (tags.childNodes.length) btn.append(tags);
    return btn;
  }

  var lastSettingsSig = '';

  function ensureShell() {
    var root = document.getElementById(ROOT_ID);
    if (root && root._sdParts) return root;
    if (root) root.remove();
    root = el('main', { id: ROOT_ID, role: 'main', 'aria-label': 'Gmail 邮件雷达' });

    var subtitle = el('span', { text: '收件箱同步中' });
    var settingsBtn = el('button', {
      type: 'button',
      className: 'sd-gr-iconbtn',
      title: 'VIP 设置',
      'aria-label': 'VIP 设置',
      'aria-pressed': 'false',
      text: '⚙',
      onClick: function () { settingsOpen = !settingsOpen; render(true); }
    });
    var top = el('div', { className: 'sd-gr-top' }, [
      el('div', { className: 'sd-gr-brand' }, [
        el('div', { className: 'sd-gr-mark', text: 'G' }),
        el('div', { className: 'sd-gr-titles' }, [
          el('strong', { text: '邮件雷达' }),
          subtitle
        ])
      ]),
      settingsBtn,
      el('button', {
        type: 'button',
        className: 'sd-gr-iconbtn',
        title: '切回原版 Gmail',
        'aria-label': '切回原版 Gmail',
        text: '⇄',
        onClick: function () { setMode('native'); }
      })
    ]);

    var filters = el('div', { className: 'sd-gr-filters', role: 'tablist', 'aria-label': '筛选' });
    var settings = el('div', { className: 'sd-gr-settings' });
    var content = el('div', { className: 'sd-gr-content' });
    var scanCount = el('span', { text: '已扫描 0 封' });
    var foot = el('div', { className: 'sd-gr-foot' }, [
      scanCount,
      el('button', {
        type: 'button',
        className: 'sd-gr-linkbtn',
        text: '在浏览器打开收件箱',
        onClick: function (e) { openExternal(accountBase() + '#inbox', e); }
      })
    ]);

    root.append(top, filters, settings, content, foot);
    root._sdParts = { subtitle: subtitle, settingsBtn: settingsBtn, filters: filters, settings: settings, content: content, scanCount: scanCount };
    lastSettingsSig = '';
    document.documentElement.append(root);
    return root;
  }

  function render(force) {
    if (!isInboxListView()) {
      teardownRadarDom(false);
      return;
    }

    injectStyle();
    var mails = collectMails();
    var fingerprint = JSON.stringify(mails.map(function (m) {
      return [m.threadId, m.unread, m.code, m.vip, m.subject, m.time, filter, settingsOpen, viewMode, vipKeywords.join('|')];
    }));
    if (!force && fingerprint === lastFingerprint && document.getElementById(ROOT_ID)) {
      applyChrome();
      return;
    }
    lastFingerprint = fingerprint;

    var root = ensureShell();
    var parts = root._sdParts;

    var c = counts(mails);
    var list = filtered(mails);
    var codeMail = topCodeMail(list);

    parts.subtitle.textContent = c.unread ? (c.unread + ' 封未读') : '收件箱同步中';
    parts.settingsBtn.setAttribute('aria-pressed', settingsOpen ? 'true' : 'false');

    parts.filters.replaceChildren();
    var tabs = [
      ['all', '全部', c.all],
      ['code', '验证码', c.code],
      ['vip', 'VIP', c.vip],
      ['unread', '未读', c.unread]
    ];
    tabs.forEach(function (tab) {
      parts.filters.append(el('button', {
        type: 'button',
        className: 'sd-gr-chip',
        role: 'tab',
        'aria-selected': filter === tab[0] ? 'true' : 'false',
        onClick: function () { saveFilter(tab[0]); render(true); }
      }, [
        tab[1],
        el('span', { className: 'sd-gr-badge', text: String(tab[2]) })
      ]));
    });

    parts.settings.className = 'sd-gr-settings' + (settingsOpen ? ' open' : '');
    var settingsSig = settingsOpen + '|' + vipKeywords.join('|');
    if (settingsOpen) {
      var existingInput = parts.settings.querySelector('input');
      var preserveInput = existingInput && (document.activeElement === existingInput || existingInput.value.trim() !== '');
      if (settingsSig !== lastSettingsSig || (!preserveInput && !existingInput)) {
        renderSettings(parts.settings);
        lastSettingsSig = settingsSig;
      }
    } else if (settingsSig !== lastSettingsSig) {
      parts.settings.replaceChildren();
      lastSettingsSig = settingsSig;
    }

    parts.content.replaceChildren();
    var showCode = !!codeMail;
    if (showCode) parts.content.append(renderCodeCard(codeMail));

    var scroller = el('div', { className: 'sd-gr-list' });
    var listForRows = list;
    if (showCode && codeMail) {
      listForRows = list.filter(function (m) {
        return m !== codeMail &&
          !(m.threadId && codeMail.threadId && m.threadId === codeMail.threadId) &&
          !(m.code && codeMail.code && m.code === codeMail.code && m.subject === codeMail.subject);
      });
    }
    if (!listForRows.length) {
      if (showCode) {
        scroller.append(el('div', { className: 'sd-gr-end', text: '以上为全部匹配邮件' }));
      } else {
        var copy = emptyCopy();
        scroller.append(el('div', { className: 'sd-gr-empty' }, [
          el('div', {}, [
            el('div', { className: 'sd-gr-empty-ico', text: '✉️' }),
            el('strong', { text: copy.title }),
            el('span', { text: copy.desc })
          ])
        ]));
      }
    } else {
      listForRows.slice(0, 40).forEach(function (mail) { scroller.append(renderMailRow(mail)); });
    }
    parts.content.append(scroller);
    parts.scanCount.textContent = '已扫描 ' + mails.length + ' 封';

    applyChrome();
  }

  function teardownRadarDom(removeStyle) {
    document.body.classList.remove('sd-gr-active');
    document.body.classList.remove('sd-gr-native');
    var root = document.getElementById(ROOT_ID);
    if (root) root.remove();
    var fab = document.getElementById(FAB_ID);
    if (fab) fab.classList.remove('sd-gr-fab-show');
    if (removeStyle) {
      var st = document.getElementById(STYLE_ID);
      if (st) st.remove();
    }
    lastFingerprint = '';
    lastSettingsSig = '';
  }

  function scheduleRender() {
    window.clearTimeout(debounceTimer);
    debounceTimer = window.setTimeout(function () { render(false); }, 180);
  }

  function isOwnNode(node) {
    if (!node) return false;
    var elem = node.nodeType === 1 ? node : node.parentElement;
    return !!(elem && elem.closest && elem.closest('#' + ROOT_ID + ', #' + FAB_ID + ', #' + STYLE_ID));
  }

  function isIgnoredMutation(m) {
    if (isOwnNode(m.target)) return true;
    if (m.type === 'attributes' && m.target === document.body && m.attributeName === 'class') return true;
    return false;
  }

  function startObserver() {
    if (observer) return;
    observer = new MutationObserver(function (records) {
      if (records.every(isIgnoredMutation)) return;
      scheduleRender();
    });
    observer.observe(document.documentElement, {
      childList: true,
      subtree: true,
      characterData: true,
      attributes: true,
      attributeFilter: ['style', 'class', 'hidden']
    });
  }

  function boot() {
    bootTries += 1;
    if (isInboxListView()) {
      window.clearInterval(bootTimer);
      startObserver();
      render(true);
      return;
    }
    if (bootTries > 80) {
      window.clearInterval(bootTimer);
      startObserver();
    }
  }

  injectStyle();
  ensureFab();
  bootTimer = window.setInterval(boot, 250);
  boot();
  window.addEventListener('hashchange', function () { scheduleRender(); });
})();
