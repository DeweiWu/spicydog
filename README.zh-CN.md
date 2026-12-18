<p align="center"><img src="Resources/SpicyDogMark.png" width="88" alt="辣狗"></p>
<h1 align="center">辣狗 · SpicyDog</h1>
<p align="center"><strong><a href="./README.md">English</a> · 简体中文</strong></p>

<p align="center"><strong>把常用网页变成 Mac 刘海下的工具卡。</strong><br>
鼠标移到刘海处，日程、待办和热榜并排展开。移开后自动收起。</p>
<p align="center">
  <a href="https://github.com/nimingzhang/spicydog/releases/latest/download/SpicyDog.dmg"><strong>下载 SpicyDog.dmg ↓</strong></a> ·
  <a href="https://github.com/nimingzhang/spicydog/releases">版本记录</a> ·
  <a href="plugins/">脚本库</a><br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a><br>
  <sub>Apple 芯片 · macOS 13 及以上 · 无刘海也可通过菜单栏或快捷键展开</sub>
</p>

![辣狗面板展开效果，热榜、日程和待办三张卡片并排显示](docs/panel.png)

<sub>图中为演示数据。热榜是内置示例，日程和待办是自定义卡片。</sub>

## 添加第一张卡片

打开 DMG，把「辣狗」拖入「应用程序」并启动。右键点击菜单栏的辣狗图标，选择「工具设置…」。

- **添加常用网页**　进入「工具卡」→「添加工具卡」，在「打开网址」填入链接，点击「添加」。
- **试用内置热榜**　进入「插件仓库」，点击 Hacker News 热榜旁的「安装示例」。

<details>
<summary>查看工具卡和插件仓库截图</summary>

![添加和管理工具卡](docs/tools.png)
![安装 Hacker News 热榜示例](docs/plugins.png)

</details>

## 官方插件

在设置中添加以下仓库地址，即可浏览可用插件。安装前请先检查脚本内容。

`https://github.com/nimingzhang/spicydog`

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
