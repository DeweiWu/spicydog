# 辣狗版本管理

应用更新使用公开 GitHub Releases，与工具卡订阅分开。每次发布递增 Info.plist 中的 CFBundleVersion，并使用新的三段版本号。

1. 执行 bash Tests/repository.sh。设置 SPICYDOG_NOTES 为纯文本更新说明，运行 bash build.sh。
2. 核对 Developer ID 签名、公证状态和版本。构建脚本默认使用临时签名。签名或公证改变安装包后必须重新生成更新清单。
3. 使用 vX.Y.Z 标签创建正式 Release，同时上传工作区根目录的 SpicyDog.dmg 和本次生成的 build/update.json，保持文件名不变并设为 Latest。不要覆盖已经发布的资产。
4. 从上一版手动检查更新，核对版本、更新说明、重启和用户配置。首次支持应用更新的版本为 0.2.0（33），更早的版本需要手动安装。

## 更新签名

通过 SPICYDOG_SIGNING_KEY 指定仓库外的私钥文件，默认读取仓库上一级 .spicydog-signing/release.key。仅发布者持有私钥，离线加密备份，不得上传。没有私钥的构建只生成本地安装包。

独立分发的分支应更换 AppRelease.base 和应用标识，运行 swift Packaging/Sign.swift init /外部目录/release.key 生成自己的密钥，将输出公钥写入 Info.plist 的 UpdatePublicKey。已有安装仅信任内置公钥，不能直接更换。
