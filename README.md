<p align="center"><img src="Resources/SpicyDogMark.png" width="88" alt="SpicyDog"></p>
<h1 align="center">SpicyDog · 辣狗</h1>
<p align="center"><strong>English · <a href="./README.zh-CN.md">简体中文</a></strong></p>

<p align="center"><strong>Turn your favorite websites into cards under your Mac’s notch.</strong><br>
Hover over the notch to see your calendar, tasks, and headlines side by side. Move the pointer away to hide the cards.</p>
<p align="center">
  <a href="https://github.com/nimingzhang/spicydog/releases/latest/download/SpicyDog.dmg"><strong>Download SpicyDog.dmg ↓</strong></a> ·
  <a href="https://github.com/nimingzhang/spicydog/releases">Releases</a> ·
  <a href="#official-plugins">Subscribe to plugins</a><br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a><br>
  <sub>Apple silicon · macOS 13 or later · On Macs without a notch, use the menu bar icon or a keyboard shortcut.</sub>
</p>

![SpicyDog showing headlines, a calendar, and a task list below the notch](docs/panel.png)

<sub>Demo data. Hacker News is built in. The calendar and task cards are custom examples.</sub>

## Add your first card

Open the DMG, drag the app to Applications, and launch it. Right-click the SpicyDog menu bar icon and choose **Settings…**.

- **Add a website** — Go to **Cards → Add Card**, enter the site’s address in **Home URL**, then click **Add**.
- **Try Hacker News** — Go to **Plugins** and click **Install Example** next to Hacker News.

SpicyDog follows your Mac’s language. To switch between English and Simplified Chinese, open **System Settings → General → Language & Region → Applications**, add SpicyDog, choose a language and relaunch the app. Websites and plugin content may use their own language.

## Official plugins

<p align="center">
  <a href="docs/hn.png"><img src="docs/hn.png" width="32%" alt="Hacker News"></a>
  <a href="docs/sspai.png"><img src="docs/sspai.png" width="32%" alt="SSPai"></a>
  <a href="docs/ambient-noise.png"><img src="docs/ambient-noise.png" width="32%" alt="Ambient Noise"></a>
</p>

Copy this address to subscribe to the official plugin repository.

```text
https://raw.githubusercontent.com/nimingzhang/spicydog/main/index.json
```

1. Right-click the menu bar icon and open **Settings… → Plugins**. If you already have a subscription, click **Add Repository**.
2. Paste the address, click **Preview**, then **Subscribe**.
3. Choose a plugin and click **Install**. Subscribing tracks new plugins and updates without installing every card.

Plugin names link to their source code. **Only install scripts you trust. They can read the pages they run on.**

<!-- plugins:start -->

| Plugin | What it does |
| --- | --- |
| [Ambient Noise](plugins/AmbientNoise.user.js) | Mix rain, wind and other sounds or choose a preset. |
| [Gmail Radar](plugins/GmailRadar.user.js) | Copy verification codes and highlight mail from VIP senders. |
| [Hacker News](plugins/HN.user.js) | Browse top stories, scores and discussions. |
| [SSPai](plugins/SSPai.user.js) | Browse featured articles and open them in your default browser. |
| [V2EX Hot](plugins/V2EX.user.js) | Browse V2EX hot topics, switch tabs, and read posts and replies. |

<!-- plugins:end -->

For uninterrupted audio, turn off **Refresh on open** on the Ambient Noise card.

## Customize a card with AI

Ask AI to write a JavaScript userscript that shows only what you need, such as today’s meetings instead of a full calendar.

> [!WARNING]
> **Script safety and privacy**
>
> **Scripts can read the contents of matching pages. Only run scripts you trust. Never share login credentials or unredacted private data with AI.**

1. In **Settings… → Cards**, click **Copy AI Prompt** at the bottom. Paste the guide into your AI chat and add your request.

   > Create a SpicyDog userscript for https://news.ycombinator.com/ that shows only the top five stories with rank, title, and comment count. Open articles in my default browser and keep the list in the card. Return the full script.

2. Copy the full script. Choose **Add Card → Add Script → Paste Script**. Check **Home URL** and click **Add**.

To restore the original page, open **Edit Card → Edit Script**, turn off **Enable Script**, then click **Save**.

[Example script](plugins/HN.user.js) · [Script guide (Chinese)](docs/scripts.md) · [Contribute a script (Chinese)](plugins/README.md)

<details>
<summary>Build from source</summary>

Install Apple Command Line Tools and Python 3, then run `./build.sh` from the repository root. The first build downloads and verifies Sparkle. The installer is written to `../SpicyDog.dmg`. Run `./update.command` to build and attempt installation.

[Build and release guide (Chinese)](RELEASE.md)

</details>

## License

SpicyDog’s code, scripts, examples, and documentation text are available under the [MIT License](LICENSE). The [name, logo, mascot, and brand artwork](BRAND.md) are excluded. Third-party components retain their own licenses.
