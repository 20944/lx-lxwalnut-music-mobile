#!/usr/bin/env bash
#
# sync-upstream.sh —— 拉取原作者最新版本并应用自定义改动
#
# 用法：
#   ./sync-upstream.sh [分支或tag]
#
# 示例：
#   ./sync-upstream.sh              # 拉 master 最新
#   ./sync-upstream.sh v26.12.01    # 拉指定 tag
#
# 输出：
#   ./upstream-work/   新版本源码（已应用全部改动）
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REF="${1:-master}"
UPSTREAM_URL="https://github.com/WalnutBai/lx-lxwalnut-music-mobile.git"
WORK_DIR="$SCRIPT_DIR/upstream-work"

RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; BLUE=$'\033[34m'; NC=$'\033[0m'
info() { echo "${BLUE}[信息]${NC} $*"; }
ok()   { echo "${GREEN}[成功]${NC} $*"; }
warn() { echo "${YELLOW}[警告]${NC} $*"; }
fail() { echo "${RED}[失败]${NC} $*" >&2; }

echo "========================================"
echo " 同步原作者版本 + 应用自定义改动"
echo "========================================"
info "上游: $UPSTREAM_URL"
info "版本: $REF"
echo

# ---------- 拉取 ----------
if [ -d "$WORK_DIR/.git" ]; then
  info "已有工作目录，更新中..."
  cd "$WORK_DIR"
  for i in 1 2 3 4 5; do
    if git -c http.postBuffer=524288000 -c http.version=HTTP/1.1 \
           -c http.lowSpeedLimit=500 -c http.lowSpeedTime=120 \
           fetch origin --depth=1 "$REF" 2>&1 | tail -3; then
      break
    fi
    warn "第 $i 次拉取失败，重试..."
    sleep 5
  done
  git checkout -f FETCH_HEAD
else
  info "全新克隆..."
  rm -rf "$WORK_DIR"
  for i in 1 2 3 4 5; do
    if git clone --depth=1 --branch "$REF" "$UPSTREAM_URL" "$WORK_DIR" 2>&1 | tail -5; then
      break
    fi
    warn "第 $i 次克隆失败，重试..."
    sleep 5
    rm -rf "$WORK_DIR"
  done
fi

if [ ! -f "$WORK_DIR/package.json" ]; then
  fail "拉取失败，目录不完整"
  exit 1
fi

VERSION=$(grep -o '"version": *"[^"]*"' "$WORK_DIR/package.json" | head -1 | grep -o '[0-9][^"]*')
ok "已拉取版本: $VERSION"
echo

# ---------- 应用补丁 ----------
info "应用自定义改动..."
echo
bash "$SCRIPT_DIR/apply-patches.sh" "$WORK_DIR" --no-backup

echo
ok "完成！新版本源码在: $WORK_DIR"
echo
echo "下一步:"
echo "  cd $WORK_DIR && npm ci"
echo "  cd android && ./gradlew assembleDebug -PembedBundle=true"
