#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export GH_HOST=github.com
case "${1:-}" in
    --check) ;;
    "")
        if ! command -v gh >/dev/null; then
            command -v brew >/dev/null || { echo '请先安装 GitHub CLI https://cli.github.com/'; exit 1; }
            brew install gh
        fi
        gh auth status --hostname github.com >/dev/null 2>&1 || gh auth login --hostname github.com --git-protocol https --web
        ;;
    *) echo "用法: ./deploy.command [--check]"; exit 2 ;;
esac
exec python3 Packaging/deploy.py "$@"
