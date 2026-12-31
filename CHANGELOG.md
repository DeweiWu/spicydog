# Changelog

## 0.2.8

### What's New

- Added the V2EX Hot plugin to the official catalog for browsing hot topics, switching tabs, reading posts and replies, and signing in inside the card.
- Updated the built-in card adaptation guide and script template to avoid nested `:has()` selectors and use JS-assigned `data-*` attributes for complex containers.

### 更新内容

- 官方插件列表新增「V2EX 最热」，支持浏览热门话题、切换频道、卡内阅读帖子与回复以及卡内登录。
- 更新内置卡片适配指南与脚本模板，提示避免嵌套使用 `:has()`，复杂容器改由 JS 打 `data-*` 标记匹配样式。

## 0.2.7

### What's New

- Cards can show content while images and embedded frames are still loading. Reopening the panel lets an active request finish.
- SpicyDog reuses notch and card animations and skips redundant layout work when you reopen the panel.
- The app stops the glow animation when hidden and skips repeated screen checks while the pointer rests outside the notch.

### 更新内容

- 卡片可以在图片和嵌入页面加载完成前显示内容。加载中再次展开面板，会继续当前请求。
- 反复展开面板时，复用刘海光效和卡片入场动画，减少重复布局，保留原有动效。
- 刘海光效隐藏后停止播放。鼠标停在触发区域外时，减少后台屏幕检测。

## 0.2.6

### What's New

- SpicyDog now follows your macOS language preference for English and Simplified Chinese.
- Cached cards blur slightly while refreshing and fade into focus when ready. The spinner stays centered on first load and no longer covers the top corner of a cached card.

### 更新内容

- 辣狗界面支持简体中文和英文，跟随 macOS 语言偏好。
- 刷新时轻微模糊上次的画面，新内容就绪后平滑恢复清晰。首次加载仍显示居中提示，刷新时不再遮挡卡片右上角。

## 0.2.5

### What's New

- Choose whether each card refreshes when opened. Use the toolbar or card settings to turn it off for music players. Refresh is on by default.
- Install scripts from GitHub and GitLab file links and handle redirects more reliably.
- Bring Settings to the front from the menu bar, including when minimized.
- Preserve saved settings if the configuration cannot be read.

### 更新内容

- 每张工具卡都可以单独设置「展开时自动刷新」，默认开启。音乐播放器等需要保留页面的卡片，可在悬停工具栏或编辑页关闭刷新。
- 支持直接粘贴 GitHub、GitLab 文件页面链接安装脚本，优化跳转处理。
- 从菜单栏打开设置时，窗口会移到前台，最小化的窗口也会恢复。
- 配置读取失败时保留原始数据，避免意外覆盖。

## 0.2.4

### What's New

- Try the experimental mascot on Macs with a notch. Its nose shows the number of enabled cards, and it reacts when you hover.
- Keep the glow outside the mascot’s black background during animations.
- SpicyDog now appears in the Dock only while Settings is open, including when minimized.

### 更新内容

- 新增「刘海探头」实验功能。在刘海屏 Mac 上，狗狗从刘海左侧探头，鼻子上的数字显示已启用的卡片数，鼠标移入时会有动画回应。
- 调整鼻子轮廓和数字大小，让动画光晕沿黑色背景外侧显示。
- 关闭设置后自动隐藏程序坞图标。设置窗口最小化时保留图标，方便随时返回。

## 0.2.3

### What's New

- Scroll vertically through multiple rows of cards and optionally dim the desktop behind them.
- Click the Dock icon to open settings, or choose Tool Settings at the top of the menu bar icon’s context menu.
- Filter repository plugins by status and expand a plugin to manage automatic updates.

### 更新内容

- 工具卡支持多行纵向滚动，优化卡片间距，可在设置中开启「展开时压暗桌面」。
- 点击程序坞图标直接打开设置，菜单栏右键菜单将「工具设置」放在首位。
- 插件仓库可按新增、已安装、可更新筛选，展开插件即可管理自动更新。

## 0.2.2

### What's New

- Retry failed HTTPS downloads from trusted self-hosted plugin repositories using the certificate you approved. A changed certificate still requires confirmation.

### 更新内容

- 改善自签名 HTTPS 插件仓库的兼容性。系统连接失败时，辣狗会使用已确认的证书重试。证书变化时仍需重新确认。

## 0.2.1

### What's New

- Open General → App Updates to see your current version, check for updates, or turn automatic checks on or off.

### 更新内容

- 在「通用」的「应用更新」分组中，可以查看当前版本、手动检查更新，或开关自动检查功能。
