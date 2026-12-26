#!/bin/bash
# 安装/更新：退出旧版 → 覆盖 → 清除本程序的旧授权 → 打开新版
set -euo pipefail
cd "$(dirname "$0")"
pkill -x FinderCut || true
sleep 1
ditto "剪切助手.app" "/Applications/剪切助手.app"
tccutil reset Accessibility local.findercut || true
open "/Applications/剪切助手.app"
