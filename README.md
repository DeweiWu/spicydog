<p align="center">
  <img src="Resources/SpicyDogMark.png" width="104" alt="辣狗">
</p>

<h1 align="center">辣狗 · SpicyDog</h1>

<p align="center"><strong>把常看的网页，放到 Mac 的刘海下面。</strong></p>
<p align="center">
  <a href="https://github.com/nimingzhang/spicydog/releases/latest/download/SpicyDog.dmg"><strong>下载 macOS 版 ↓</strong></a>
  &nbsp; · &nbsp; <a href="https://github.com/nimingzhang/spicydog/releases">版本记录</a>
  &nbsp; · &nbsp; <a href="docs/scripts.md">脚本指南</a>
</p>
<p align="center"><sub>Apple 芯片 · macOS 13 或更高版本 · 支持无刘海屏幕</sub></p>

写代码时想扫一眼热榜，开会前想看一眼日程？把鼠标移到屏幕顶部，常用网页就会并排展开。看完移开鼠标，面板自动收起，原来的窗口还在眼前。

<p align="center">
  <img src="docs/panel.png" width="960" alt="刘海下方并排展开热榜、日程和待办，鼠标悬停在日程卡上时显示返回、首页和刷新按钮">
  <br>
  <sub>面板展开效果 · 热榜使用内置脚本，日程与待办为自定义网页示例。图中均为演示数据。</sub>
</p>

## 先试试 Hacker News 热榜

1. 打开下载的 `SpicyDog.dmg`，把「辣狗」拖进「应用程序」并启动。
2. 右键点击菜单栏的辣狗图标，选择「工具设置…」→「插件仓库」，在「内置示例」中点击「安装示例」。
3. 把鼠标移到刘海处，或左键点击菜单栏图标，即可浏览文章标题、得分和评论数。

<p align="center">
  <img src="docs/plugins.png" width="820" alt="插件仓库的内置示例区域，Hacker News 热榜旁有安装示例按钮">
</p>

**没有刘海？** 在「通用」里开启「在无刘海屏幕顶部中央也能展开」，或设置一个面板快捷键。展开速度、自动收起和背景透明度也在这里调整。

## 换成你每天都用的网页

**直接添加网址。** 在「工具卡」里点「添加工具卡」，填入「打开网址」并保存。无需写脚本。拖动列表调整顺序，也可以给每张卡选一个底边颜色。

<p align="center">
  <img src="docs/tools.png" width="820" alt="辣狗的工具卡设置，可调整网页顺序、开关和适配脚本">
</p>

**只看网页里的一小块。** 想让热榜只显示标题和评论数？点「卡片适配指南」里的「复制给 AI」，补充网址和想保留的内容，再把检查过的脚本粘贴到「添加脚本」里。[查看内置示例源码](Resources/HN.user.js)

**安装现成的脚本。** 在「插件仓库」粘贴仓库地址或 `.user.js` 直链，点「预览」后再安装。可同时订阅多个仓库，取消订阅也会保留已安装的卡片。脚本能读取匹配页面的内容，请只安装可信来源的脚本。

<details>
<summary>安装、更新与旧版迁移</summary>

当前预编译版使用本地临时签名，未经 Apple 公证，首次打开时 macOS 可能提示无法验证开发者。

从旧标识版本迁移时，请先退出旧版，手动安装新版并重新配置工具卡和订阅。从 0.2.0（构建 34）开始，应用通过 Sparkle 检查更新。右键点击菜单栏图标，选择「检查更新…」即可手动检查。

</details>

<details>
<summary>从源码构建</summary>

安装 Apple Command Line Tools 和 Python 3，在仓库根目录运行 `./build.sh`。首次构建会下载并校验 Sparkle。安装包输出到上一级目录的 `SpicyDog.dmg`。如需构建后尝试安装，运行 `./update.command`。

[工具卡脚本开发](docs/scripts.md) · [构建与发布](RELEASE.md)

</details>
