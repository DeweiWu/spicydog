<p align="center"><img src="Resources/SpicyDogMark.png" width="88" alt="辣狗"></p>
<h1 align="center">辣狗 · SpicyDog</h1>
<p align="center"><strong><a href="./README.md">English</a> · 简体中文</strong></p>

<p align="center"><strong>把常用网页变成 Mac 刘海下的工具卡。</strong><br>
鼠标移到刘海处，日程、待办和热榜并排展开。移开后自动收起。</p>
<p align="center">
  <a href="https://github.com/nimingzhang/spicydog/releases/latest/download/SpicyDog.dmg"><strong>下载 SpicyDog.dmg ↓</strong></a> ·
  <a href="https://github.com/nimingzhang/spicydog/releases">版本记录</a> ·
  <a href="#官方插件">订阅插件</a><br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a><br>
  <sub>Apple 芯片 · macOS 13 及以上 · 无刘海也可通过菜单栏或快捷键展开</sub>
</p>

![辣狗面板展开效果，热榜、日程和待办三张卡片并排显示](docs/panel.png)

<sub>图中为演示数据。热榜是内置示例，日程和待办是自定义卡片。</sub>

## 添加第一张卡片

打开 DMG，把「辣狗」拖入「应用程序」并启动。右键点击菜单栏的辣狗图标，选择「工具设置…」。

- **添加常用网页**　进入「工具卡」→「添加工具卡」，在「打开网址」填入链接，点击「添加」。
- **试用内置热榜**　进入「插件仓库」，点击 Hacker News 热榜旁的「安装示例」。

辣狗默认跟随 Mac 的系统语言。如需单独切换简体中文或英文，请在「系统设置」→「通用」→「语言与地区」→「应用程序」中添加辣狗，选择语言后重新启动应用。网页和插件内容保留各自的语言。

<details>
<summary>查看工具卡和插件仓库截图</summary>

![添加和管理工具卡](docs/tools.png)
![安装 Hacker News 热榜示例](docs/plugins.png)

</details>

## 官方插件

<p align="center">
  <a href="docs/hn.png"><img src="docs/hn.png" width="32%" alt="Hacker News 热榜"></a>
  <a href="docs/sspai.png"><img src="docs/sspai.png" width="32%" alt="少数派精选"></a>
  <a href="docs/ambient-noise.png"><img src="docs/ambient-noise.png" width="32%" alt="迷你白噪音"></a>
</p>

复制下方地址即可订阅辣狗官方插件仓库。

```text
https://raw.githubusercontent.com/nimingzhang/spicydog/main/index.json
```

1. 右键点击菜单栏的辣狗图标，进入「工具设置…」→「插件仓库」。如果已订阅其他仓库，先点「添加仓库」。
2. 粘贴地址，点击「预览」，确认仓库名称为 SpicyDog 后点击「订阅仓库」。
3. 选择需要的插件，点击「安装」。订阅后会跟踪新插件和版本变化，不会自动安装所有卡片。

点击插件名可查看源码。**脚本可以读取匹配页面的内容，请只安装可信脚本。**

<!-- plugins:start -->

| 插件 | 功能 |
| --- | --- |
| [迷你白噪音](plugins/AmbientNoise.user.js) | 把 A Soft Murmur 变成刘海里的迷你混音台：一键场景、逐轨调音、播放与静音 |
| [Gmail 邮件雷达](plugins/GmailRadar.user.js) | 未读验证码置顶一键复制，VIP 重要邮件高亮提醒 |
| [Hacker News 热榜](plugins/HN.user.js) | 浏览首页文章、得分和评论 |
| [少数派精选](plugins/SSPai.user.js) | 把少数派首页整理成杂志风精选列表，显示作者、点赞与评论，点击在默认浏览器打开 |
| [V2EX 最热](plugins/V2EX.user.js) | 浏览 V2EX 热门话题、切换频道并在卡内阅读帖子与回复 |

<!-- plugins:end -->

使用迷你白噪音时，建议在编辑工具卡时关闭「展开时自动刷新」，避免再次展开面板时打断播放。

## 用 AI 定制工具卡

让 AI 写一段 JavaScript 脚本，只保留你关心的信息和操作。比如，让日历卡片只显示今天的会议。

> [!WARNING]
> **脚本安全与隐私**
>
> **脚本能读取匹配页面的内容，请只运行可信脚本。不要向 AI 提供登录凭证或未脱敏的数据。**

1. 在「工具卡」底部点击「复制给 AI」，把指南粘贴到 AI 对话框，再写上你的需求。

   > 请为 https://news.ycombinator.com/ 生成完整的辣狗 UserScript。只显示前 5 条新闻的排名、标题和评论数。点击标题用默认浏览器打开原文，卡片停留在热榜。

2. 复制 AI 返回的完整代码，依次点击「添加工具卡」→「添加脚本」→「粘贴脚本」，核对网址后点击「添加」。

要恢复原网页，关闭「启用脚本」并保存。

[热榜源码](plugins/HN.user.js) · [脚本开发指南](docs/scripts.md) · [提交脚本 PR](plugins/README.md)

<details>
<summary>从源码构建</summary>

安装 Apple Command Line Tools 和 Python 3，在仓库根目录运行 `./build.sh`。首次构建会下载并校验 Sparkle，安装包输出到 `../SpicyDog.dmg`。运行 `./update.command` 可在构建后尝试安装。

[构建与发布](RELEASE.md)

</details>

## 开源协议

辣狗的代码、脚本、示例和文档文字采用 [MIT 协议](LICENSE)。[品牌名称、标志、吉祥物及原创品牌插画](BRAND.md)不在授权范围内。第三方组件遵循各自的许可协议。
