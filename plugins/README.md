# 工具卡脚本

欢迎通过 Pull Request 分享你做的工具卡。可以参考 [Hacker News 热榜](HN.user.js)，把完整的 `.user.js` 文件放在这个目录下。

提交前请在辣狗中导入脚本并试用。在 PR 里说明适用网址、主要功能和测试方式。请勿提交登录凭证、内部网址或私人数据。

提交 PR 即表示你确认有权贡献该脚本，并同意按 [MIT 协议](../LICENSE)发布你的贡献。请保留第三方代码要求的版权和许可声明。

By submitting a pull request, you confirm that you have the right to contribute the script and agree to license your contribution under the [MIT License](../LICENSE). Preserve required third-party notices.

[脚本编写指南](../docs/scripts.md)

## 订阅索引

将脚本直接放在本目录，文件名使用英文字母、数字、下划线或连字符，以 `.user.js` 结尾，忽略大小写后不能重名。无需手改根目录的 `index.json`。GitHub Actions 会在 PR 中检查路径和数量，合入 main 后自动更新索引和中英文 README 的插件列表。客户端最多支持 100 个插件。

在仓库根目录运行 `python3 -I .github/plugin-index.py` 可根据本地文件重新生成索引及两份列表。列表读取脚本头部的 `@name` 和 `@description`。可选填 `@name:en` 和 `@description:en` 提供英文文案，未提供时使用默认文案。
