# 辣狗版本发布

0.2.0（34）开始使用 Sparkle 2.11.0。旧版需手动安装一次。应用更新与插件订阅相互独立。

## 构建与签名

首次构建会从官方 GitHub Releases 获取开发包并校验 SHA-256。离线构建可将 Sparkle-2.11.0.tar.xz 放在仓库的上一级目录，或用 SPARKLE_ARCHIVE 指定路径。缓存和解压文件位于 build 下，不提交。

发布使用仓库外的 32 字节 Ed25519 原始私钥，默认路径为 ../.spicydog-signing/release.key，也可以设置 SPICYDOG_SIGNING_KEY。签名脚本将其编码后通过标准输入传给 Sparkle。请离线备份私钥，禁止上传。没有私钥时仅生成本地安装包。独立分发前请替换应用标识、SUFeedURL 和 SUPublicEDKey。

## 一键发布

双击仓库根目录的 deploy.command，或在仓库中运行 ./deploy.command。首次运行如缺少 gh，会通过 Homebrew 安装 GitHub CLI，并在需要时打开 GitHub 登录。使用有目标仓库写权限的账号。无需手工填写密钥或令牌。

先复核改动并提交到 main。若当前版本已正式发布，直接运行 ./deploy.command 只同步 main，不重新构建、不移动标签、不修改 Release。推送后会核对远端提交、README 和截图。已有标签但发布中断时，先同步 main，再检查原标签对应的构建缓存和草稿。只有文档或发布入口变化且原产物摘要一致时，才会沿用原安装包恢复发布。远端分支出现分叉时推送会停止。

发布新版本时，先递增 Info.plist 的版本号与构建号，在 CHANGELOG.md 顶部添加对应的二级标题（如 `## 0.2.1`）和中英文说明，一起提交。deploy.command 自动将该节内容用于 GitHub Release 和 Sparkle 弹窗。可用 SPICYDOG_NOTES 覆盖。运行 ./deploy.command --check 可仅运行测试、打包并验签。正式执行会复用同一提交和说明对应的已校验产物。

脚本使用原子推送提交 main 和轻量标签，创建草稿并检查两份资产的 SHA-256，随后设为 Latest。失败后在同一提交重试。不会强推或覆盖已发布版本。若已有草稿资产与本地产物不同，先在 GitHub 核对草稿。当前发布使用临时签名，适合明确接受未公证安装包的用户。

## 手动发布步骤

1. 提升 Info.plist 中的 CFBundleVersion 和三段版本号。运行 bash Tests/repository.sh。
2. 可用 SPICYDOG_NOTES 设置 Markdown 更新说明。运行 bash build.sh，确认生成了新清单。当前脚本仅针对构建机器架构，采用本地临时签名。公开分发前请完成 Developer ID 签名与公证，并在最终 DMG 确定后生成清单。修改 DMG 或 XML 都会导致签名失效。
3. 使用 vX.Y.Z 标签创建 GitHub Release 草稿，上传同一次构建的上一级目录 SpicyDog.dmg 和 build/appcast.xml，保持文件名不变。发布为 Latest。清单通过 releases/latest/download/appcast.xml 获取，安装包指向具体版本的 Release。
4. 从已安装的较低构建号 Sparkle 版本检查更新，验证提示、安装、重启及配置保留。首次发布前远端尚无清单，无法在线检查更新。
