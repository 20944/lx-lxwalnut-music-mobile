#!/usr/bin/env bash
# ============================================================
#  LX-PATCH SYNC  ——  拉取原作者版本并自动应用自定义改动
# ============================================================
#  用法：
#    ./sync.sh              拉 master 最新
#    ./sync.sh v26.12.01    拉指定 tag
# ============================================================
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REF="${1:-master}"
URL="https://github.com/WalnutBai/lx-lxwalnut-music-mobile.git"
WORK="$DIR/work"

R=$'\033[31m'; G=$'\033[32m'; Y=$'\033[33m'; B=$'\033[34m'; N=$'\033[0m'
say() { echo "${B}[LX-PATCH]${N} $*"; }
ok()  { echo "${G}  ✓${N} $*"; }
warn(){ echo "${Y}  !${N} $*"; }
err() { echo "${R}  ✗${N} $*" >&2; }

echo "============================================"
echo "  LX-PATCH SYNC"
echo "============================================"
say "上游: $URL"
say "版本: $REF"
echo

# 拉取（带重试，应对网络不稳）
fetch_ok=0
if [ -d "$WORK/.git" ]; then
  say "更新已有工作目录"
  cd "$WORK"
  for i in 1 2 3 4 5; do
    if git -c http.postBuffer=524288000 -c http.version=HTTP/1.1 \
           -c http.lowSpeedLimit=300 -c http.lowSpeedTime=180 \
           fetch origin --depth=1 "$REF" 2>&1 | tail -2; then
      git checkout -f FETCH_HEAD && fetch_ok=1 && break
    fi
    warn "第 $i 次失败，重试"
    sleep 6
  done
else
  say "克隆上游"
  for i in 1 2 3 4 5; do
    rm -rf "$WORK"
    if git clone --depth=1 --branch "$REF" "$URL" "$WORK" 2>&1 | tail -2; then
      fetch_ok=1; break
    fi
    warn "第 $i 次失败，重试"
    sleep 6
  done
fi

if [ "$fetch_ok" != "1" ] || [ ! -f "$WORK/package.json" ]; then
  err "拉取失败"
  exit 1
fi

V=$(grep -o '"version": *"[^"]*"' "$WORK/package.json" | head -1 | grep -o '[0-9][^"]*')
ok "已获取版本 ${V:-未知}"
echo

# 应用补丁（工作目录是新建的，不需备份）
bash "$DIR/apply.sh" "$WORK" --no-backup

echo
ok "完成，源码在: $WORK"
