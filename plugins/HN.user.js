// ==UserScript==
// @name Hacker News 热榜
// @description 浏览首页文章、得分和评论
// @version 1.0.0
// @url https://news.ycombinator.com/
// @match https://news.ycombinator.com/
// @match https://news.ycombinator.com/news
// @run-at document-end
// @grant none
// ==/UserScript==
(() => {
  if (document.getElementById('sd-hn')) return;
  const root = document.createElement('main');
  root.id = 'sd-hn';
  function add(parent, tag, label) {
    const el = document.createElement(tag);
    el.textContent = label;
    parent.append(el);
    return el;
  }
  const header = add(root, 'header', '');
  add(header,'b','Y');
  add(header,'strong','Hacker News');
  add(header,'small','首页热榜');
  let rank = 0;
  for (const row of document.querySelectorAll('tr.athing')) {
    const title = row.querySelector('.titleline > a');
    if (!title || !/^https?:$/.test(title.protocol)) continue;
    const info = row.nextElementSibling;
    const article = add(root,'article','');
    add(article,'em',String(++rank).padStart(2,'0'));
    const text = add(article,'div','');
    add(text,'a',title.textContent).href = title.href;
    const details = add(text,'footer','');
    const score = info?.querySelector('.score')?.textContent.match(/\d+/)?.[0];
    const count = info?.textContent.match(/(\d+)\s+comments?/i)?.[1];
    add(details,'span', [title.hostname.replace(/^www\./,''), score && score+' 分'].filter(Boolean).join('  ·  '));
    if (/^\d+$/.test(row.id)) add(details,'a',count ? count+' 条评论' : '讨论').href = '/item?id='+row.id;
  }
  if (!rank) return;
  add(document.head,'style',`
    body:has(> #sd-hn){margin:0;background:#fff;color:#22252a}
    body:has(> #sd-hn)>:not(#sd-hn){display:none!important}
    #sd-hn{font:14px/1.4 -apple-system,sans-serif;padding:0 16px 10px}
    #sd-hn header,#sd-hn article,#sd-hn footer{display:flex;gap:10px;align-items:center}
    #sd-hn header{padding:12px 0;position:sticky;top:0;background:#fff}
    #sd-hn b{background:#f60;color:white;border-radius:5px;width:23px;line-height:23px;text-align:center}
    #sd-hn small{margin-left:auto;color:#777}
    #sd-hn article{padding:10px 0;border-top:1px solid #8883;align-items:baseline}
    #sd-hn em{font:600 13px ui-monospace,monospace;color:#ed6208}
    #sd-hn a{color:inherit;font-weight:600;overflow-wrap:anywhere;text-decoration:none}
    #sd-hn footer{font-size:12px;color:#69717b;margin-top:4px;flex-wrap:wrap}
    #sd-hn footer a{font-weight:400}
    #sd-hn a:hover{color:#e85b00;text-decoration:underline}
    @media(prefers-color-scheme:dark){
      body:has(> #sd-hn),#sd-hn header{background:#202124;color:#f5f5f5}
      #sd-hn footer,#sd-hn small{color:#b2b5bb}
    }`);
  document.body.append(root);
})();
