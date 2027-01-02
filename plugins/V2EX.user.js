// ==UserScript==
// @name         V2EX 最热
// @name:en      V2EX Hot
// @description  浏览 V2EX 热门话题、切换频道并在卡内阅读帖子与回复
// @description:en Browse V2EX hot topics, switch tabs, and read posts and replies.
// @version      1.0.2
// @url          https://www.v2ex.com/?tab=hot
// @match        https://www.v2ex.com/
// @match        https://www.v2ex.com/?*
// @match        https://www.v2ex.com/t/*
// @match        https://www.v2ex.com/edit/topic/*
// @match        https://www.v2ex.com/append/topic/*
// @run-at       document-end
// @grant        GM_addStyle
// ==/UserScript==

(function () {
    'use strict';

    const READY_ATTR = 'spicydogReady';
    const LIST_STATE_KEY = 'sd_v2ex_list_state';
    document.documentElement.dataset[READY_ATTR] = 'false';

    const ROOT = 'html[data-sd-v2ex]';
    const LIST_ROOT = 'html[data-sd-v2ex="list"]';
    const LIST_BOX = `${LIST_ROOT} #Main > .box[data-sd-v2ex-box="1"]`;
    const TOPIC_ROOT = 'html[data-sd-v2ex="topic"]';
    const TOPIC_BOX = `${TOPIC_ROOT} #Main > .box[data-sd-v2ex-topic="1"]`;
    const REPLIES_BOX = `${TOPIC_ROOT} #topic-replies`;
    const EDIT_ROOT = 'html[data-sd-v2ex="edit"]';
    const EDIT_BOX = `${EDIT_ROOT} #Main > .box[data-sd-v2ex-edit="1"]`;

    GM_addStyle(`
        @media (max-width: 420px) {
            /* 公共外层：仅在命中列表页、帖子详情页或编辑/附言页时生效，避免误伤登录/验证页 */
            ${ROOT} {
                color-scheme: light !important;
                background: transparent !important;
                overflow-x: hidden !important;
                --mnt-title: #172033;
                --mnt-text: #263244;
                --mnt-muted: #475569;
                --mnt-accent: #175cd3;
                --mnt-hot: #b45309;
                --mnt-divider: rgba(30, 41, 59, 0.14);
                --mnt-control-bg: rgba(255, 255, 255, 0.72);
                --mnt-control-border: rgba(30, 41, 59, 0.18);
                --mnt-surface-soft: rgba(255, 255, 255, 0.56);
            }
            ${ROOT} body {
                min-width: 0 !important;
                width: 100% !important;
                margin: 0 !important;
                padding: 0 !important;
                background: transparent !important;
                color: var(--mnt-text) !important;
                font: 13px/1.5 -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif !important;
                overflow-x: hidden !important;
            }

            ${ROOT} #Top,
            ${ROOT} #Leftbar,
            ${ROOT} #Rightbar,
            ${ROOT} #Bottom,
            ${ROOT} .scroll-top,
            ${ROOT} #Wrapper > .sep20,
            ${ROOT} #Wrapper > .c,
            ${ROOT} #Main > .sep20,
            ${ROOT} #Main ins.adsbygoogle,
            ${ROOT} #Main .reply-ad,
            ${ROOT} #Main div:has(> ins.adsbygoogle),
            ${ROOT} #Main .cell:has(> ins.adsbygoogle) {
                display: none !important;
            }

            ${ROOT} #Wrapper,
            ${ROOT} #Wrapper.Night,
            ${ROOT} #Wrapper > .content,
            ${ROOT} #Main,
            ${ROOT} #Main .box,
            ${ROOT} #Main .cell,
            ${ROOT} #Main .inner,
            ${ROOT} #Main .header,
            ${ROOT} #Main .subtle,
            ${ROOT} #Main .topic_buttons,
            ${ROOT} #Main .ps_container,
            ${ROOT} #Main table,
            ${ROOT} #Main tbody,
            ${ROOT} #Main tr,
            ${ROOT} #Main td {
                background: transparent !important;
                background-image: none !important;
                box-shadow: none !important;
            }

            ${ROOT} #Wrapper {
                padding: 0 !important;
                text-align: left !important;
            }
            ${ROOT} #Wrapper > .content {
                min-width: 0 !important;
                max-width: none !important;
                width: 100% !important;
                margin: 0 !important;
                padding: 0 !important;
            }
            ${ROOT} #Main {
                width: 100% !important;
                margin: 0 !important;
                padding: 8px 10px 46px !important;
                box-sizing: border-box !important;
                min-width: 0 !important;
            }
            ${ROOT} #Main .box {
                border: none !important;
                border-radius: 0 !important;
                margin: 0 !important;
                padding: 0 !important;
                color: var(--mnt-text) !important;
            }

            /* 公共顶部操作栏与按钮 */
            #sd-v2ex-header,
            #sd-v2ex-detail-header,
            #sd-v2ex-edit-header {
                display: flex;
                align-items: center;
                justify-content: space-between;
                flex-wrap: wrap;
                gap: 6px;
                padding: 2px 0 8px;
                border-bottom: 1px solid var(--mnt-divider);
            }
            .sd-v2ex-heading {
                display: flex;
                align-items: baseline;
                gap: 6px;
                min-width: 0;
            }
            .sd-v2ex-title {
                margin: 0;
                font-size: 14px;
                font-weight: 650;
                line-height: 1.3;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
            }
            .sd-v2ex-count {
                font-size: 11px;
                font-variant-numeric: tabular-nums;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
            }
            .sd-v2ex-actions {
                display: flex;
                align-items: center;
                flex-wrap: wrap;
                gap: 5px;
            }
            .sd-v2ex-btn {
                appearance: none;
                -webkit-appearance: none;
                display: inline-flex;
                align-items: center;
                justify-content: center;
                min-height: 28px;
                padding: 0 8px;
                border-radius: 7px;
                border: 1px solid var(--mnt-control-border) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font: 500 12px/1 -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
                cursor: pointer;
                text-decoration: none !important;
                white-space: nowrap;
            }
            .sd-v2ex-btn:hover {
                background: #ffffff !important;
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }
            .sd-v2ex-btn-accent {
                border-color: rgba(23, 92, 211, 0.35) !important;
                background: rgba(23, 92, 211, 0.1) !important;
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
                font-weight: 600;
            }
            .sd-v2ex-btn-accent:hover {
                background: #175cd3 !important;
                border-color: #175cd3 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
            }
            .sd-v2ex-btn[aria-expanded="true"] {
                background: #175cd3 !important;
                border-color: #175cd3 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
            }
            .sd-v2ex-btn:focus-visible,
            ${ROOT} #Main a:focus-visible,
            ${ROOT} #Main button:focus-visible,
            ${ROOT} #Main input:focus-visible,
            ${ROOT} #Main textarea:focus-visible {
                outline: 2px solid var(--mnt-accent) !important;
                outline-offset: 1px !important;
            }

            /* ==================== 列表页 ==================== */
            ${LIST_ROOT} #Main > .box:not([data-sd-v2ex-box="1"]) {
                display: none !important;
            }
            ${LIST_BOX} {
                counter-reset: sd-v2ex-rank;
            }
            ${LIST_BOX} #Tabs {
                display: none !important;
                padding: 8px 0 !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                font-size: 0 !important;
            }
            ${LIST_BOX}[data-sd-tabs-open="true"] #Tabs {
                display: flex !important;
                flex-wrap: wrap !important;
                gap: 5px !important;
                align-items: center !important;
            }
            ${LIST_BOX} #Tabs > a:not([href^="/?tab="]) {
                display: none !important;
            }
            ${LIST_BOX} #Tabs a.tab:link,
            ${LIST_BOX} #Tabs a.tab:visited,
            ${LIST_BOX} #Tabs a.tab:active {
                display: inline-flex !important;
                align-items: center !important;
                min-height: 26px !important;
                margin: 0 !important;
                padding: 0 8px !important;
                border-radius: 6px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-size: 12px !important;
                line-height: 1.2 !important;
                text-decoration: none !important;
            }
            ${LIST_BOX} #Tabs a.tab:hover {
                background: #ffffff !important;
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }
            ${LIST_BOX} #Tabs a.tab_current:link,
            ${LIST_BOX} #Tabs a.tab_current:visited,
            ${LIST_BOX} #Tabs a.tab_current:active {
                display: inline-flex !important;
                align-items: center !important;
                min-height: 26px !important;
                margin: 0 !important;
                padding: 0 8px !important;
                border-radius: 6px !important;
                border: 1px solid #175cd3 !important;
                background: #175cd3 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
                font-size: 12px !important;
                font-weight: 600 !important;
                line-height: 1.2 !important;
                text-decoration: none !important;
            }
            ${LIST_BOX} #SecondaryTabs {
                display: none !important;
            }

            ${LIST_BOX} .cell.item {
                padding: 9px 0 !important;
                border: none !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                min-width: 0 !important;
            }
            ${LIST_BOX} .cell.item table,
            ${LIST_BOX} .cell.item tbody {
                display: block !important;
                width: 100% !important;
            }
            ${LIST_BOX} .cell.item tr {
                display: flex !important;
                align-items: flex-start !important;
                gap: 8px !important;
                width: 100% !important;
                min-width: 0 !important;
                counter-increment: sd-v2ex-rank;
            }
            ${LIST_BOX} .cell.item tr::before {
                content: counter(sd-v2ex-rank);
                flex: 0 0 18px;
                padding-top: 2px;
                font-size: 12px;
                font-weight: 650;
                line-height: 1.3;
                text-align: right;
                font-variant-numeric: tabular-nums;
                color: var(--mnt-muted);
            }
            ${LIST_BOX} .cell.item[data-sd-top="1"] tr::before {
                color: var(--mnt-hot);
            }

            ${LIST_BOX} .cell.item td:nth-child(1),
            ${LIST_BOX} .cell.item td:nth-child(2) {
                display: none !important;
            }
            ${LIST_BOX} .cell.item td:nth-child(3) {
                display: block !important;
                flex: 1 1 auto !important;
                width: auto !important;
                min-width: 0 !important;
                padding: 0 !important;
            }
            ${LIST_BOX} .cell.item td:nth-child(4) {
                display: block !important;
                flex: 0 0 auto !important;
                width: auto !important;
                padding: 1px 0 0 !important;
                text-align: right !important;
            }

            ${LIST_BOX} .item_title {
                display: block !important;
                font-size: 13px !important;
                line-height: 1.4 !important;
                font-weight: 600 !important;
                white-space: normal !important;
                overflow-wrap: anywhere !important;
                word-break: break-word !important;
            }
            ${LIST_BOX} .item_title a.topic-link:link,
            ${LIST_BOX} .item_title a.topic-link:active {
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
                text-decoration: none !important;
            }
            ${LIST_BOX} .item_title a.topic-link:visited {
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
            }
            ${LIST_BOX} .item_title a.topic-link:hover {
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
                text-decoration: underline !important;
            }

            ${LIST_BOX} .cell.item .sep5 {
                display: none !important;
            }
            ${LIST_BOX} .topic_info {
                display: flex !important;
                align-items: center !important;
                flex-wrap: wrap !important;
                gap: 6px !important;
                margin-top: 5px !important;
                font-size: 0 !important;
                line-height: 1 !important;
                color: var(--mnt-muted) !important;
            }
            ${LIST_BOX} .topic_info .votes,
            ${LIST_BOX} .topic_info strong {
                display: none !important;
            }
            ${LIST_BOX} .topic_info a.node:link,
            ${LIST_BOX} .topic_info a.node:visited,
            ${LIST_BOX} .topic_info a.node:active {
                display: inline-block !important;
                padding: 2px 6px !important;
                border-radius: 5px !important;
                border: 1px solid rgba(30, 41, 59, 0.12) !important;
                background: var(--mnt-surface-soft) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-size: 11px !important;
                line-height: 1.35 !important;
                text-decoration: none !important;
            }
            ${LIST_BOX} .topic_info a.node:hover {
                background: #ffffff !important;
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }
            ${LIST_BOX} .topic_info > span[title] {
                font-size: 11px !important;
                line-height: 1.35 !important;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
            }

            ${LIST_BOX} a.count_livid:link,
            ${LIST_BOX} a.count_livid:active,
            ${LIST_BOX} a.count_blue:link,
            ${LIST_BOX} a.count_blue:active,
            ${LIST_BOX} a.count_green:link,
            ${LIST_BOX} a.count_green:active {
                display: inline-block !important;
                min-width: 24px !important;
                padding: 2px 7px !important;
                border-radius: 999px !important;
                border: 1px solid rgba(30, 41, 59, 0.14) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
                font-size: 11px !important;
                font-weight: 650 !important;
                line-height: 1.4 !important;
                text-align: center !important;
                font-variant-numeric: tabular-nums !important;
                text-decoration: none !important;
            }
            ${LIST_BOX} a.count_orange:link,
            ${LIST_BOX} a.count_orange:active {
                display: inline-block !important;
                min-width: 24px !important;
                padding: 2px 7px !important;
                border-radius: 999px !important;
                border: 1px solid #b45309 !important;
                background: #b45309 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
                font-size: 11px !important;
                font-weight: 650 !important;
                line-height: 1.4 !important;
                text-align: center !important;
                font-variant-numeric: tabular-nums !important;
                text-decoration: none !important;
            }
            ${LIST_BOX} a.count_livid:visited,
            ${LIST_BOX} a.count_orange:visited,
            ${LIST_BOX} a.count_blue:visited,
            ${LIST_BOX} a.count_green:visited {
                border: 1px solid rgba(30, 41, 59, 0.12) !important;
                background: rgba(226, 232, 240, 0.78) !important;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
            }
            ${LIST_BOX} a.count_livid:hover,
            ${LIST_BOX} a.count_orange:hover,
            ${LIST_BOX} a.count_blue:hover,
            ${LIST_BOX} a.count_green:hover {
                border-color: var(--mnt-accent) !important;
                background: #ffffff !important;
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }

            ${LIST_BOX} > .inner {
                padding: 10px 0 4px !important;
                border: none !important;
                font-size: 12px !important;
                color: var(--mnt-muted) !important;
            }
            ${LIST_BOX} > .inner a:link,
            ${LIST_BOX} > .inner a:visited,
            ${LIST_BOX} > .inner a:active {
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
                font-weight: 500 !important;
                text-decoration: none !important;
            }
            ${LIST_BOX} > .inner a:hover {
                text-decoration: underline !important;
            }
            #sd-v2ex-empty {
                padding: 20px 8px;
                text-align: center;
                font-size: 12px;
                color: var(--mnt-muted) !important;
            }

            /* ==================== 帖子详情页 ==================== */
            ${TOPIC_BOX} .header {
                padding: 10px 0 8px !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
            }
            ${TOPIC_BOX} .header > .fr,
            ${TOPIC_BOX} .header > .sep10 {
                display: none !important;
            }
            ${TOPIC_BOX} .header > .flex-one-row {
                display: flex !important;
                align-items: center !important;
                gap: 4px !important;
                margin-bottom: 6px !important;
                font-size: 11px !important;
                color: var(--mnt-muted) !important;
            }
            ${TOPIC_BOX} .header > .flex-one-row a:link,
            ${TOPIC_BOX} .header > .flex-one-row a:visited {
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
                text-decoration: none !important;
            }
            ${TOPIC_BOX} .header > .flex-one-row a:hover {
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }
            ${TOPIC_BOX} .header h1 {
                margin: 0 0 6px !important;
                padding: 0 !important;
                font-size: 15px !important;
                line-height: 1.4 !important;
                font-weight: 700 !important;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
                overflow-wrap: anywhere !important;
                word-break: break-word !important;
            }
            ${TOPIC_BOX} .header .votes {
                display: inline-flex !important;
                align-items: center !important;
                gap: 4px !important;
                margin-right: 4px !important;
            }
            ${TOPIC_BOX} .header .votes a.vote:link,
            ${TOPIC_BOX} .header .votes a.vote:visited {
                display: inline-flex !important;
                align-items: center !important;
                padding: 1px 6px !important;
                border-radius: 5px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-size: 11px !important;
                line-height: 1.4 !important;
                text-decoration: none !important;
            }
            ${TOPIC_BOX} .header small.gray {
                font-size: 11px !important;
                line-height: 1.45 !important;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
            }
            ${TOPIC_BOX} .header small.gray a:link,
            ${TOPIC_BOX} .header small.gray a:visited {
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-weight: 600 !important;
                text-decoration: none !important;
            }

            /* 正文与附言 */
            ${TOPIC_BOX} > .cell {
                padding: 10px 0 !important;
                border: none !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
            }
            ${TOPIC_BOX} .subtle {
                padding: 8px 0 8px 9px !important;
                margin: 8px 0 !important;
                border: none !important;
                border-left: 2px solid rgba(23, 92, 211, 0.42) !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
            }
            ${TOPIC_BOX} .subtle .fade {
                display: block !important;
                font-size: 11px !important;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
                margin-bottom: 4px !important;
            }
            ${TOPIC_BOX} .subtle .sep5 {
                display: none !important;
            }

            ${TOPIC_ROOT} .topic_content,
            ${TOPIC_ROOT} .reply_content,
            ${TOPIC_ROOT} .markdown_body {
                font-size: 13px !important;
                line-height: 1.55 !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                overflow-wrap: anywhere !important;
                word-break: break-word !important;
            }
            ${TOPIC_ROOT} .markdown_body h1,
            ${TOPIC_ROOT} .markdown_body h2,
            ${TOPIC_ROOT} .markdown_body h3,
            ${TOPIC_ROOT} .markdown_body h4 {
                margin: 10px 0 6px !important;
                padding: 0 !important;
                border: none !important;
                font-size: 13.5px !important;
                line-height: 1.4 !important;
                font-weight: 700 !important;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
            }
            ${TOPIC_ROOT} .markdown_body p {
                margin: 0 0 8px !important;
            }
            ${TOPIC_ROOT} .markdown_body p:last-child {
                margin-bottom: 0 !important;
            }
            ${TOPIC_ROOT} .markdown_body ul,
            ${TOPIC_ROOT} .markdown_body ol {
                margin: 4px 0 8px !important;
                padding-left: 18px !important;
            }
            ${TOPIC_ROOT} .markdown_body li {
                margin: 2px 0 !important;
            }
            ${TOPIC_ROOT} .markdown_body blockquote {
                margin: 6px 0 !important;
                padding: 4px 8px !important;
                border-left: 2px solid var(--mnt-divider) !important;
                color: var(--mnt-muted) !important;
            }
            ${TOPIC_ROOT} .markdown_body pre {
                margin: 6px 0 !important;
                padding: 8px !important;
                border-radius: 6px !important;
                border: 1px solid var(--mnt-divider) !important;
                background: rgba(255, 255, 255, 0.78) !important;
                color: var(--mnt-title) !important;
                font-size: 11.5px !important;
                line-height: 1.45 !important;
                white-space: pre-wrap !important;
                overflow-wrap: anywhere !important;
                overflow-x: auto !important;
            }
            ${TOPIC_ROOT} .markdown_body code {
                padding: 1px 4px !important;
                border-radius: 4px !important;
                background: rgba(255, 255, 255, 0.72) !important;
                color: var(--mnt-title) !important;
                font-size: 11.5px !important;
            }
            ${TOPIC_ROOT} .markdown_body pre code {
                padding: 0 !important;
                background: transparent !important;
            }
            ${TOPIC_ROOT} .topic_content img,
            ${TOPIC_ROOT} .reply_content img {
                max-width: 100% !important;
                height: auto !important;
                border-radius: 6px !important;
            }
            ${TOPIC_ROOT} .topic_content a:link,
            ${TOPIC_ROOT} .topic_content a:visited,
            ${TOPIC_ROOT} .reply_content a:link,
            ${TOPIC_ROOT} .reply_content a:visited {
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
                text-decoration: underline !important;
            }

            /* 主题页顶部的提示/报错盒子，需保持可见可用 */
            ${TOPIC_ROOT} #Main > .box[data-sd-v2ex-notice="1"] {
                display: block !important;
                padding: 8px 0 !important;
                margin: 0 0 8px !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                color: var(--mnt-text) !important;
            }
            ${TOPIC_ROOT} #Main > .box[data-sd-v2ex-notice="1"] .problem,
            ${TOPIC_ROOT} #Main > .box[data-sd-v2ex-notice="1"] .inner,
            ${TOPIC_ROOT} #Main > .box[data-sd-v2ex-notice="1"] .cell {
                padding: 6px 0 !important;
                color: var(--mnt-text) !important;
            }
            ${TOPIC_ROOT} #Main > .box[data-sd-v2ex-notice="1"] a:link,
            ${TOPIC_ROOT} #Main > .box[data-sd-v2ex-notice="1"] a:visited {
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }

            /* 帖子操作栏（登录态可见） */
            ${TOPIC_BOX} .topic_buttons {
                display: flex !important;
                flex-wrap: wrap !important;
                align-items: center !important;
                gap: 6px !important;
                padding: 8px 0 !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                font-size: 11px !important;
                color: var(--mnt-muted) !important;
            }
            ${TOPIC_BOX} .topic_buttons a.tb:link,
            ${TOPIC_BOX} .topic_buttons a.tb:visited {
                display: inline-flex !important;
                align-items: center !important;
                min-height: 24px !important;
                padding: 0 7px !important;
                border-radius: 6px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                text-decoration: none !important;
            }

            /* 回复列表头部与标签 */
            ${REPLIES_BOX} {
                margin-top: 8px !important;
            }
            ${REPLIES_BOX} > .box > .cell:first-child {
                padding: 8px 0 !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                font-size: 12px !important;
                color: var(--mnt-muted) !important;
            }
            ${REPLIES_BOX} > .box > .cell:first-child .fr {
                float: none !important;
                display: flex !important;
                flex-wrap: wrap !important;
                gap: 4px !important;
                margin: 0 0 6px !important;
            }
            ${REPLIES_BOX} a.tag:link,
            ${REPLIES_BOX} a.tag:visited {
                display: inline-flex !important;
                align-items: center !important;
                gap: 3px !important;
                padding: 1px 6px !important;
                border-radius: 5px !important;
                border: 1px solid rgba(30, 41, 59, 0.12) !important;
                background: var(--mnt-surface-soft) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-size: 11px !important;
                text-decoration: none !important;
            }

            /* 分页条 */
            ${REPLIES_BOX} .ps_container {
                padding: 8px 0 !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
            }
            ${REPLIES_BOX} .ps_container > table,
            ${REPLIES_BOX} .ps_container > table > tbody {
                display: block !important;
                width: 100% !important;
            }
            ${REPLIES_BOX} .ps_container > table > tbody > tr {
                display: flex !important;
                align-items: center !important;
                justify-content: space-between !important;
                flex-wrap: wrap !important;
                gap: 6px !important;
                width: 100% !important;
            }
            ${REPLIES_BOX} .ps_container > table > tbody > tr > td {
                display: flex !important;
                align-items: center !important;
                flex-wrap: wrap !important;
                gap: 4px !important;
                width: auto !important;
                padding: 0 !important;
            }
            ${REPLIES_BOX} .ps_container .page_input {
                display: none !important;
            }
            ${REPLIES_BOX} .ps_container a.page_normal:link,
            ${REPLIES_BOX} .ps_container a.page_normal:visited,
            ${REPLIES_BOX} .ps_container a.page_current:link,
            ${REPLIES_BOX} .ps_container a.page_current:visited {
                display: inline-flex !important;
                align-items: center !important;
                justify-content: center !important;
                min-width: 24px !important;
                min-height: 24px !important;
                padding: 0 6px !important;
                border-radius: 6px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-size: 11px !important;
                text-decoration: none !important;
            }
            ${REPLIES_BOX} .ps_container a.page_current:link,
            ${REPLIES_BOX} .ps_container a.page_current:visited {
                background: #175cd3 !important;
                border-color: #175cd3 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
                font-weight: 600 !important;
            }
            ${REPLIES_BOX} .ps_container .super.button {
                display: inline-flex !important;
                align-items: center !important;
                justify-content: center !important;
                min-width: 26px !important;
                min-height: 24px !important;
                padding: 0 6px !important;
                border-radius: 6px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: var(--mnt-control-bg) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
                font-size: 12px !important;
            }
            ${REPLIES_BOX} .ps_container .super.button.disable_now {
                opacity: 0.45 !important;
            }

            /* 单条回复 */
            ${REPLIES_BOX} .cell[data-reply-id] {
                padding: 9px 0 !important;
                border: none !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] table,
            ${REPLIES_BOX} .cell[data-reply-id] tbody,
            ${REPLIES_BOX} .cell[data-reply-id] tr {
                display: block !important;
                width: 100% !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] td:nth-child(1),
            ${REPLIES_BOX} .cell[data-reply-id] td:nth-child(2) {
                display: none !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] td:nth-child(3) {
                display: block !important;
                width: 100% !important;
                min-width: 0 !important;
                padding: 0 !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] .flex-one-row {
                display: flex !important;
                align-items: center !important;
                justify-content: space-between !important;
                flex-wrap: wrap !important;
                gap: 5px !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] strong a.dark:link,
            ${REPLIES_BOX} .cell[data-reply-id] strong a.dark:visited {
                font-size: 12px !important;
                font-weight: 650 !important;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
                text-decoration: none !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] .badges {
                display: inline-flex !important;
                align-items: center !important;
                gap: 4px !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] .badge {
                display: inline-block !important;
                padding: 1px 5px !important;
                border-radius: 4px !important;
                font-size: 10px !important;
                font-weight: 650 !important;
                line-height: 1.3 !important;
                border: 1px solid rgba(30, 41, 59, 0.16) !important;
                background: var(--mnt-surface-soft) !important;
                color: var(--mnt-text) !important;
                -webkit-text-fill-color: var(--mnt-text);
            }
            ${REPLIES_BOX} .cell[data-reply-id] .badge.op {
                border-color: rgba(23, 92, 211, 0.35) !important;
                background: rgba(23, 92, 211, 0.12) !important;
                color: var(--mnt-accent) !important;
                -webkit-text-fill-color: var(--mnt-accent);
            }
            ${REPLIES_BOX} .cell[data-reply-id] .ago {
                font-size: 11px !important;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
            }
            ${REPLIES_BOX} .cell[data-reply-id] .no {
                display: inline-block !important;
                padding: 1px 6px !important;
                border-radius: 999px !important;
                background: var(--mnt-surface-soft) !important;
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
                font-size: 10.5px !important;
                font-variant-numeric: tabular-nums !important;
            }
            ${REPLIES_BOX} .cell[data-reply-id] .sep5 {
                height: 5px !important;
            }

            /* 登录态底部回复框 */
            ${TOPIC_ROOT} #reply-box {
                margin-top: 10px !important;
                padding-top: 8px !important;
                border-top: 1px solid var(--mnt-divider) !important;
            }
            ${TOPIC_ROOT} #reply-box textarea,
            ${TOPIC_ROOT} #reply_content {
                width: 100% !important;
                box-sizing: border-box !important;
                min-height: 76px !important;
                padding: 8px !important;
                border-radius: 8px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: rgba(255, 255, 255, 0.85) !important;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
                font: 12.5px/1.45 -apple-system, BlinkMacSystemFont, system-ui, sans-serif !important;
            }
            ${TOPIC_ROOT} #reply-box input[type="submit"],
            ${TOPIC_ROOT} #reply-box .super.normal.button {
                min-height: 28px !important;
                padding: 0 12px !important;
                border-radius: 7px !important;
                border: 1px solid #175cd3 !important;
                background: #175cd3 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
                font-size: 12px !important;
                font-weight: 600 !important;
            }

            /* ==================== 编辑 / 附言页 ==================== */
            ${EDIT_ROOT} #Main > .box[data-sd-v2ex-notice="1"] {
                display: block !important;
                padding: 8px 0 !important;
                margin: 0 0 8px !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                color: var(--mnt-text) !important;
            }
            ${EDIT_ROOT} #Main > .box[data-sd-v2ex-notice="1"] .problem,
            ${EDIT_ROOT} #Main > .box[data-sd-v2ex-notice="1"] .inner,
            ${EDIT_ROOT} #Main > .box[data-sd-v2ex-notice="1"] .cell,
            ${EDIT_BOX} .problem,
            ${EDIT_BOX} .message {
                display: block !important;
                padding: 6px 0 !important;
                color: var(--mnt-text) !important;
                overflow-wrap: anywhere !important;
                word-break: break-word !important;
            }
            ${EDIT_BOX} .header,
            ${EDIT_BOX} > .cell:first-child {
                padding: 10px 0 8px !important;
                border-bottom: 1px solid var(--mnt-divider) !important;
                font-size: 12px !important;
                color: var(--mnt-muted) !important;
            }
            ${EDIT_BOX} .header a:link,
            ${EDIT_BOX} .header a:visited,
            ${EDIT_BOX} > .cell:first-child a:link,
            ${EDIT_BOX} > .cell:first-child a:visited {
                color: var(--mnt-muted) !important;
                -webkit-text-fill-color: var(--mnt-muted);
                text-decoration: none !important;
            }
            ${EDIT_BOX} .cell,
            ${EDIT_BOX} .inner,
            ${EDIT_BOX} form {
                padding: 8px 0 !important;
                min-width: 0 !important;
            }
            ${EDIT_BOX} table,
            ${EDIT_BOX} tbody,
            ${EDIT_BOX} tr,
            ${EDIT_BOX} td {
                display: block !important;
                width: 100% !important;
                max-width: 100% !important;
                box-sizing: border-box !important;
            }
            ${EDIT_BOX} input[type="text"],
            ${EDIT_BOX} input.sll,
            ${EDIT_BOX} input.sl,
            ${EDIT_BOX} textarea,
            ${EDIT_BOX} textarea.mll,
            ${EDIT_BOX} select,
            ${EDIT_BOX} #topic_title,
            ${EDIT_BOX} #topic_content,
            ${EDIT_BOX} #topic_supplement {
                display: block !important;
                width: 100% !important;
                max-width: 100% !important;
                box-sizing: border-box !important;
                margin: 0 0 8px !important;
                padding: 8px !important;
                border-radius: 8px !important;
                border: 1px solid var(--mnt-control-border) !important;
                background: rgba(255, 255, 255, 0.85) !important;
                color: var(--mnt-title) !important;
                -webkit-text-fill-color: var(--mnt-title);
                font: 12.5px/1.45 -apple-system, BlinkMacSystemFont, system-ui, sans-serif !important;
            }
            ${EDIT_BOX} #topic_title,
            ${EDIT_BOX} textarea[name="title"] {
                min-height: 44px !important;
                resize: vertical !important;
            }
            ${EDIT_BOX} #topic_content,
            ${EDIT_BOX} #topic_supplement,
            ${EDIT_BOX} textarea[name="content"],
            ${EDIT_BOX} textarea.mll {
                min-height: 120px !important;
                resize: vertical !important;
            }
            ${EDIT_BOX} input[type="submit"],
            ${EDIT_BOX} .super.normal.button {
                display: inline-flex !important;
                align-items: center !important;
                justify-content: center !important;
                min-height: 28px !important;
                padding: 0 12px !important;
                border-radius: 7px !important;
                border: 1px solid #175cd3 !important;
                background: #175cd3 !important;
                color: #ffffff !important;
                -webkit-text-fill-color: #ffffff;
                font-size: 12px !important;
                font-weight: 600 !important;
            }
        }
    `);

    function forceLightTheme() {
        document.documentElement.dataset.siteTheme = 'light';
        document.querySelectorAll('link[data-theme-scheme="dark"]').forEach((link) => {
            link.media = 'not all';
        });
        const wrapper = document.getElementById('Wrapper');
        if (wrapper) wrapper.classList.remove('Night');
    }

    function openExternally(rawHref, event) {
        if (!rawHref) return false;
        let parsed;
        try {
            parsed = new URL(rawHref, window.location.href);
        } catch {
            return false;
        }
        if ((parsed.protocol !== 'http:' && parsed.protocol !== 'https:') || parsed.username || parsed.password) {
            return false;
        }
        if (window.SpicyDog && typeof window.SpicyDog.openInBrowser === 'function') {
            if (event) {
                event.preventDefault();
                event.stopPropagation();
            }
            window.SpicyDog.openInBrowser(parsed.href);
            return true;
        }
        return false;
    }

    function saveListState() {
        try {
            sessionStorage.setItem(
                LIST_STATE_KEY,
                JSON.stringify({
                    url: window.location.href,
                    scrollY: window.scrollY || 0,
                })
            );
        } catch {
            // ignore storage errors
        }
    }

    function readListState() {
        try {
            const raw = sessionStorage.getItem(LIST_STATE_KEY);
            return raw ? JSON.parse(raw) : null;
        } catch {
            return null;
        }
    }

    function clearListState() {
        try {
            sessionStorage.removeItem(LIST_STATE_KEY);
        } catch {
            // ignore
        }
    }

    function restoreListScrollIfMatched() {
        const saved = readListState();
        if (!saved) return;
        if (saved.url !== window.location.href || typeof saved.scrollY !== 'number') {
            // 回到非来源列表页时丢弃过期滚动位置，避免稍后切回原频道时误跳转
            clearListState();
            return;
        }
        clearListState();
        window.requestAnimationFrame(() => {
            window.scrollTo(0, saved.scrollY);
        });
    }

    function findTopicBox() {
        const boxes = document.querySelectorAll('#Main > .box');
        for (const box of boxes) {
            if (box.querySelector('.header h1')) return box;
        }
        return null;
    }

    function markTopicNoticeBoxes(topicBox) {
        document.querySelectorAll('#Main > .box').forEach((box) => {
            if (box !== topicBox) box.dataset.sdV2exNotice = '1';
        });
    }

    function isSessionBoundTopicAction(pathname) {
        return (
            /^\/(?:favorite|unfavorite|thank|ignore|unignore)\/(?:topic|reply)\/\d+$/.test(pathname) ||
            /^\/(?:edit|append)\/topic\/\d+$/.test(pathname)
        );
    }

    function editorTopicId(pathname) {
        const match = String(pathname || '').match(/^\/(?:edit|append)\/topic\/(\d+)\/?$/);
        return match ? match[1] : null;
    }

    function isSignInPage() {
        if (document.querySelector('#Main form[action="/signin"], #Main form[action^="/signin?"]')) {
            return true;
        }
        const header = document.querySelector('#Main .header');
        const headerText = header ? header.textContent : '';
        return /sign\s*in|登录/i.test(`${document.title} ${headerText}`);
    }

    function findEditorBox() {
        const boxes = document.querySelectorAll('#Main > .box');
        for (const box of boxes) {
            if (
                box.querySelector(
                    'form[action*="/edit/topic/"], form[action*="/append/topic/"], #topic_title, #topic_content, #topic_supplement, textarea[name="content"]'
                )
            ) {
                return box;
            }
        }
        return boxes.length ? boxes[0] : null;
    }

    function markEditorNoticeBoxes(editBox) {
        document.querySelectorAll('#Main > .box').forEach((box) => {
            if (box !== editBox) box.dataset.sdV2exNotice = '1';
        });
    }

    function isLoggedIn() {
        if (document.querySelector('#Top a[href^="/signin"], #Rightbar a[href^="/signin"]')) {
            return false;
        }
        return Boolean(
            document.querySelector(
                '#Top a[href^="/member/"], #Top a[href^="/settings"], #Rightbar a[href^="/member/"]'
            )
        );
    }

    function createLoginButton() {
        if (isLoggedIn()) return null;
        const loginBtn = document.createElement('button');
        loginBtn.type = 'button';
        loginBtn.className = 'sd-v2ex-btn sd-v2ex-btn-accent';
        loginBtn.textContent = '登录';
        loginBtn.addEventListener('click', () => {
            const next = encodeURIComponent(window.location.pathname + window.location.search);
            window.location.href = `/signin?next=${next}`;
        });
        return loginBtn;
    }

    function initListPage(tabsEl) {
        const listBox = tabsEl.closest('.box');
        if (!listBox) return;

        document.documentElement.dataset.sdV2ex = 'list';
        listBox.dataset.sdV2exBox = '1';
        forceLightTheme();

        const items = listBox.querySelectorAll('.cell.item');
        items.forEach((item, index) => {
            if (index < 3) item.dataset.sdTop = '1';
            else delete item.dataset.sdTop;
        });

        const currentTab = tabsEl.querySelector('a.tab_current');
        const tabLabel = currentTab ? currentTab.textContent.trim() : '最热';

        let header = document.getElementById('sd-v2ex-header');
        if (!header) {
            header = document.createElement('div');
            header.id = 'sd-v2ex-header';

            const heading = document.createElement('div');
            heading.className = 'sd-v2ex-heading';

            const title = document.createElement('h1');
            title.className = 'sd-v2ex-title';
            const count = document.createElement('span');
            count.className = 'sd-v2ex-count';
            heading.append(title, count);

            const actions = document.createElement('div');
            actions.className = 'sd-v2ex-actions';

            const tabsBtn = document.createElement('button');
            tabsBtn.type = 'button';
            tabsBtn.className = 'sd-v2ex-btn';
            tabsBtn.textContent = '频道';
            tabsBtn.setAttribute('aria-expanded', 'false');
            tabsBtn.addEventListener('click', () => {
                const open = listBox.dataset.sdTabsOpen === 'true';
                listBox.dataset.sdTabsOpen = open ? 'false' : 'true';
                tabsBtn.setAttribute('aria-expanded', open ? 'false' : 'true');
            });

            const originBtn = document.createElement('button');
            originBtn.type = 'button';
            originBtn.className = 'sd-v2ex-btn';
            originBtn.textContent = '原站';
            originBtn.addEventListener('click', (event) => {
                if (!openExternally(window.location.href, event)) {
                    window.open(window.location.href, '_blank', 'noopener,noreferrer');
                }
            });

            actions.append(tabsBtn, originBtn);
            const loginBtn = createLoginButton();
            if (loginBtn) actions.append(loginBtn);
            header.append(heading, actions);
            listBox.prepend(header);
        }

        const titleEl = header.querySelector('.sd-v2ex-title');
        const countEl = header.querySelector('.sd-v2ex-count');
        if (titleEl) titleEl.textContent = `V2EX · ${tabLabel}`;
        if (countEl) countEl.textContent = `${items.length} 条`;

        let emptyEl = document.getElementById('sd-v2ex-empty');
        if (items.length === 0) {
            if (!emptyEl) {
                emptyEl = document.createElement('div');
                emptyEl.id = 'sd-v2ex-empty';
                emptyEl.textContent = '当前频道暂无主题，可点击底部刷新重试。';
                tabsEl.insertAdjacentElement('afterend', emptyEl);
            }
        } else if (emptyEl) {
            emptyEl.remove();
        }

        restoreListScrollIfMatched();
    }

    function initTopicPage(topicBox) {
        document.documentElement.dataset.sdV2ex = 'topic';
        topicBox.dataset.sdV2exTopic = '1';
        markTopicNoticeBoxes(topicBox);
        forceLightTheme();

        let header = document.getElementById('sd-v2ex-detail-header');
        if (!header) {
            header = document.createElement('div');
            header.id = 'sd-v2ex-detail-header';

            const backBtn = document.createElement('button');
            backBtn.type = 'button';
            backBtn.className = 'sd-v2ex-btn';
            backBtn.textContent = '← 返回';
            backBtn.addEventListener('click', () => {
                const saved = readListState();
                if (saved && saved.url) {
                    window.location.href = saved.url;
                    return;
                }
                if (window.history.length > 1) {
                    window.history.back();
                    return;
                }
                window.location.href = 'https://www.v2ex.com/?tab=hot';
            });

            const actions = document.createElement('div');
            actions.className = 'sd-v2ex-actions';

            const originBtn = document.createElement('button');
            originBtn.type = 'button';
            originBtn.className = 'sd-v2ex-btn';
            originBtn.textContent = '原站';
            originBtn.addEventListener('click', (event) => {
                if (!openExternally(window.location.href, event)) {
                    window.open(window.location.href, '_blank', 'noopener,noreferrer');
                }
            });

            actions.append(originBtn);
            const loginBtn = createLoginButton();
            if (loginBtn) actions.append(loginBtn);
            header.append(backBtn, actions);
            topicBox.prepend(header);
        }
    }

    function initEditorPage(editBox, topicId) {
        document.documentElement.dataset.sdV2ex = 'edit';
        editBox.dataset.sdV2exEdit = '1';
        markEditorNoticeBoxes(editBox);
        forceLightTheme();

        let header = document.getElementById('sd-v2ex-edit-header');
        if (!header) {
            header = document.createElement('div');
            header.id = 'sd-v2ex-edit-header';

            const backBtn = document.createElement('button');
            backBtn.type = 'button';
            backBtn.className = 'sd-v2ex-btn';
            backBtn.textContent = '← 返回';
            backBtn.addEventListener('click', () => {
                window.location.href = `/t/${topicId}`;
            });

            const actions = document.createElement('div');
            actions.className = 'sd-v2ex-actions';

            const originBtn = document.createElement('button');
            originBtn.type = 'button';
            originBtn.className = 'sd-v2ex-btn';
            originBtn.textContent = '原站';
            originBtn.addEventListener('click', (event) => {
                if (!openExternally(window.location.href, event)) {
                    window.open(window.location.href, '_blank', 'noopener,noreferrer');
                }
            });

            actions.append(originBtn);
            header.append(backBtn, actions);
            editBox.prepend(header);
        }
    }

    function bindNavigation() {
        if (window.__sdV2exNavBound) return;
        window.__sdV2exNavBound = true;

        document.addEventListener(
            'click',
            (event) => {
                if (event.defaultPrevented || event.button !== 0) return;
                const link = event.target && event.target.closest ? event.target.closest('a[href]') : null;
                if (!link) return;

                const main = document.getElementById('Main');
                if (!main || !main.contains(link)) return;

                const rawHref = (link.getAttribute('href') || '').trim();
                if (!rawHref || rawHref.startsWith('#') || rawHref.startsWith('javascript:')) {
                    return;
                }

                let parsed;
                try {
                    parsed = new URL(link.href, window.location.href);
                } catch {
                    return;
                }

                const sameOrigin = parsed.origin === window.location.origin;
                const mode = document.documentElement.dataset.sdV2ex;

                if (mode === 'list') {
                    // 频道切换、登录页与帖子详情均在卡内同窗口跳转；点击帖子前记录列表地址与滚动位置
                    if (
                        sameOrigin &&
                        (parsed.pathname === '/' ||
                            parsed.pathname.startsWith('/t/') ||
                            parsed.pathname === '/signin')
                    ) {
                        if (parsed.pathname.startsWith('/t/')) {
                            saveListState();
                        }
                        return;
                    }
                    openExternally(parsed.href, event);
                    return;
                }

                if (mode === 'topic') {
                    // 帖子分页、返回首页/频道、登录页、站内其他帖子，以及依赖当前 WebView 会话
                    // once token 的收藏/取消收藏/感谢/忽略等操作保留卡内打开
                    if (
                        sameOrigin &&
                        (parsed.pathname.startsWith('/t/') ||
                            parsed.pathname === '/' ||
                            parsed.pathname === '/signin' ||
                            link.classList.contains('page_normal') ||
                            link.classList.contains('page_current') ||
                            isSessionBoundTopicAction(parsed.pathname))
                    ) {
                        return;
                    }
                    // 站外链接、用户主页、节点页、标签页交给系统浏览器
                    openExternally(parsed.href, event);
                    return;
                }

                if (mode === 'edit') {
                    // 返回帖子、首页、登录页，以及同一主题的编辑/附言地址保留卡内；表单 POST 不走链接拦截
                    if (
                        sameOrigin &&
                        (parsed.pathname.startsWith('/t/') ||
                            parsed.pathname === '/' ||
                            parsed.pathname === '/signin' ||
                            isSessionBoundTopicAction(parsed.pathname))
                    ) {
                        return;
                    }
                    openExternally(parsed.href, event);
                }
            },
            true
        );
    }

    function init() {
        bindNavigation();

        const tabsEl = document.querySelector('#Main #Tabs');
        if (tabsEl) {
            initListPage(tabsEl);
            return;
        }

        if (window.location.pathname.startsWith('/t/')) {
            const topicBox = findTopicBox();
            if (topicBox) initTopicPage(topicBox);
            return;
        }

        const topicId = editorTopicId(window.location.pathname);
        if (!topicId || isSignInPage()) return;
        const editBox = findEditorBox();
        if (editBox) initEditorPage(editBox, topicId);
    }

    try {
        init();
    } finally {
        document.documentElement.dataset[READY_ATTR] = 'true';
    }
})();
