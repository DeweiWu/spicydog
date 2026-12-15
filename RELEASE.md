# 辣狗版本发布

0.2.0（34）开始使用 Sparkle 2.11.0。旧版需手动安装一次。应用更新与插件订阅相互独立。

## 构建与签名

首次构建会从官方 GitHub Releases 获取开发包并校验 SHA-256。离线构建可将 Sparkle-2.11.0.tar.xz 放在仓库的上一级目录，或用 SPARKLE_ARCHIVE 指定路径。缓存和解压文件位于 build 下，不提交。

发布使用仓库外的 32 字节 Ed25519 原始私钥，默认路径为 ../.spicydog-signing/release.key，也可以设置 SPICYDOG_SIGNING_KEY。签名脚本将其编码后通过标准输入传给 Sparkle。请离线备份私钥，禁止上传。没有私钥时仅生成本地安装包。独立分发前请替换应用标识、SUFeedURL 和 SUPublicEDKey。

## 发布步骤

1. 提升 Info.plist 中的 CFBundleVersion 和三段版本号。运行 bash Tests/repository.sh。
2. 可用 SPICYDOG_NOTES 设置 Markdown 更新说明。运行 bash build.sh，确认生成了新清单。当前脚本仅针对构建机器架构，采用本地临时签名。公开分发前请完成 Developer ID 签名与公证，并在最终 DMG 确定后生成清单。修改 DMG 或 XML 都会导致签名失效。
3. 使用 vX.Y.Z 标签创建 GitHub Release 草稿，上传同一次构建的上一级目录 SpicyDog.dmg 和 build/appcast.xml，保持文件名不变。发布为 Latest。清单通过 releases/latest/download/appcast.xml 获取，安装包指向具体版本的 Release。
4. 从已安装的较低构建号 Sparkle 版本检查更新，验证提示、安装、重启及配置保留。首次发布前远端尚无清单，无法在线检查更新。
