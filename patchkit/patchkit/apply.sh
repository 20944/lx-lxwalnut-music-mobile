#!/usr/bin/env bash
# ============================================================
#  LX-PATCH  ——  把自定义改动应用到指定源码目录
# ============================================================
#  用法：
#    ./apply.sh <目标源码目录> [--no-backup]
#
#  示例：
#    ./apply.sh ~/lx-new
#    ./apply.sh ~/lx-new --no-backup
# ============================================================
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCHES="$DIR/patches"
TARGET="${1:-}"
BACKUP=1
[ "${2:-}" = "--no-backup" ] && BACKUP=0

R=$'\033[31m'; G=$'\033[32m'; Y=$'\033[33m'; B=$'\033[34m'; N=$'\033[0m'
say() { echo "${B}[LX-PATCH]${N} $*"; }
ok()  { echo "${G}  ✓${N} $*"; }
warn(){ echo "${Y}  !${N} $*"; }
err() { echo "${R}  ✗${N} $*" >&2; }

if [ -z "$TARGET" ]; then
  echo "用法: $0 <目标源码目录> [--no-backup]"
  exit 1
fi
[ -d "$TARGET" ] || { err "目录不存在: $TARGET"; exit 1; }
[ -f "$TARGET/package.json" ] || { err "不像本项目（缺 package.json）"; exit 1; }
TARGET="$(cd "$TARGET" && pwd)"

echo "============================================"
echo "  LX-PATCH  自定义改动应用"
echo "============================================"
say "补丁: $PATCHES"
say "目标: $TARGET"

V=$(grep -o '"version": *"[^"]*"' "$TARGET/package.json" | head -1 | grep -o '[0-9][^"]*')
say "版本: ${V:-未知}"
echo

if [ "$BACKUP" = "1" ]; then
  BK="${TARGET}.bak-$(date +%m%d-%H%M%S)"
  say "备份到 $BK"
  cp -a "$TARGET" "$BK" && ok "备份完成"
  echo
fi

APPLIED=(); FAILED=""
for p in "$PATCHES"/*.patch; do
  [ -e "$p" ] || continue
  n="$(basename "$p")"
  echo "--------------------------------------------"
  say "应用 $n"

  if git -C "$TARGET" apply --check "$p" 2>/dev/null; then
    git -C "$TARGET" apply "$p" && { ok "$n"; APPLIED+=("$n"); }
  elif git -C "$TARGET" apply --3way "$p" 2>/dev/null; then
    ok "$n (三方合并)"
    APPLIED+=("$n")
  else
    err "$n 失败"
    git -C "$TARGET" apply --check "$p" 2>&1 | head -8 | sed 's/^/      /'
    FAILED="$n"
    break
  fi
  echo
done

echo "============================================"
if [ -n "$FAILED" ]; then
  err "中断于 $FAILED"
  echo
  echo "  已应用: ${APPLIED[*]:-无}"
  echo
  echo "  手工解决:"
  echo "    cd $TARGET"
  echo "    git apply --reject $PATCHES/$FAILED"
  echo "    # 解决 .rej 文件后删除它"
  exit 1
fi

ok "全部完成"
echo
echo "  已应用:"
for a in "${APPLIED[@]:-}"; do echo "    ✓ $a"; done
echo
echo "============================================"
echo "  下一步"
echo "============================================"
echo "  1. 检查 package.json 版本号"
echo "  2. 构建:"
echo "       cd $TARGET && npm ci"
echo "       cd android && ./gradlew assembleDebug -PembedBundle=true"
echo "  3. 或推送触发 GitHub Actions"
