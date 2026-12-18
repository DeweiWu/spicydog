<p align="center"><img src="Resources/SpicyDogMark.png" width="88" alt="SpicyDog"></p>
<h1 align="center">SpicyDog · 辣狗</h1>
<p align="center"><strong>English · <a href="./README.zh-CN.md">简体中文</a></strong></p>

<p align="center"><strong>Turn your favorite websites into cards under your Mac’s notch.</strong><br>
Hover over the notch to see your calendar, tasks, and headlines side by side. Move the pointer away to hide the cards.</p>
<p align="center">
  <a href="https://github.com/nimingzhang/spicydog/releases/latest/download/SpicyDog.dmg"><strong>Download SpicyDog.dmg ↓</strong></a> ·
  <a href="https://github.com/nimingzhang/spicydog/releases">Releases</a> ·
  <a href="plugins/">Scripts</a><br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a><br>
  <sub>Apple silicon · macOS 13 or later · On Macs without a notch, use the menu bar icon or a keyboard shortcut.</sub>
</p>

![SpicyDog showing headlines, a calendar, and a task list below the notch](docs/panel.png)

<sub>Demo data. Hacker News is built in. The calendar and task cards are custom examples.</sub>

## Add your first card

Open the DMG, drag **辣狗** to Applications, and launch it. Right-click the menu bar icon and choose Settings (工具设置…).

- **Your own website** — Choose Cards (工具卡) → Add Card (添加工具卡), enter the URL (打开网址), and click Add (添加).
- **Built-in example** — Open Plugin Repository (插件仓库) and click Install Example (安装示例) next to Hacker News.

<details>
<summary>View card settings and the plugin repository</summary>

![Add and manage cards](docs/tools.png)
![Install the Hacker News example](docs/plugins.png)

</details>

## Official plugins

In Settings, add the repository below to browse available plugins. Review scripts before installing them.

`https://github.com/nimingzhang/spicydog`

## Customize a card with AI

Ask AI to write a JavaScript userscript that shows only what you need, such as today’s meetings instead of a full calendar.

> [!WARNING]
> **Script safety and privacy**
>
> **Scripts can read the contents of matching pages. Only run scripts you trust. Never share login credentials or unredacted private data with AI.**

1. At the bottom of Cards, click Copy for AI (复制给 AI). Paste the guide into your AI chat and add your request.

   > Create a SpicyDog userscript for https://news.ycombinator.com/ that shows only the top five stories with rank, title, and comment count. Open articles in my default browser and keep the list in the card. Return the full script.

2. Copy the full script. Choose Add Card → Add Script (添加脚本) → Paste Script (粘贴脚本). Check the URL and click Add.

To restore the original page, turn off Enable Script (启用脚本) and save.

[Example script](plugins/HN.user.js) · [Script guide (Chinese)](docs/scripts.md) · [Contribute a script (Chinese)](plugins/README.md)

<details>
<summary>Build from source</summary>

Install Apple Command Line Tools and Python 3, then run `./build.sh` from the repository root. The first build downloads and verifies Sparkle. The installer is written to `../SpicyDog.dmg`. Run `./update.command` to build and attempt installation.

[Build and release guide (Chinese)](RELEASE.md)

</details>

## License

SpicyDog’s code, scripts, examples, and documentation text are available under the [MIT License](LICENSE). The [name, logo, mascot, and brand artwork](BRAND.md) are excluded. Third-party components retain their own licenses.
