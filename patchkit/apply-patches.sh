#!/usr/bin/env bash
#
# apply-patches.sh —— 把本项目所有自定义改动应用到原作者新版本上
#
# 用法：
#   ./apply-patches.sh /path/to/新版本源码目录
#
# 行为：
#   1. 备份目标目录（可选，默认开启）
#   2. 按顺序应用 patches/ 下的补丁
#   3. 任一补丁失败则停止并报告冲突文件
#
# 依赖：git（用 git apply，比 patch 更可靠，支持三方合并）
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCH_DIR="$SCRIPT_DIR/patches"
TARGET="${1:-}"

RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; BLUE=$'\033[34m'; NC=$'\033[0m'

info()  { echo "${BLUE}[信息]${NC} $*"; }
ok()    { echo "${GREEN}[成功]${NC} $*"; }
warn()  { echo "${YELLOW}[警告]${NC} $*"; }
fail()  { echo "${RED}[失败]${NC} $*" >&2; }

if [ -z "$TARGET" ]; then
  echo "用法: $0 <目标源码目录> [--no-backup]"
  echo
  echo "示例:"
  echo "  $0 ~/lx-new-version"
  echo "  $0 ~/lx-new-version --no-backup"
  exit 1
fi

BACKUP=1
for arg in "${@:2}"; do
  [ "$arg" = "--no-backup" ] && BACKUP=0
done

if [ ! -d "$TARGET" ]; then
  fail "目标目录不存在: $TARGET"
  exit 1
fi

if [ ! -f "$TARGET/package.json" ]; then
  fail "目标目录不像本项目（缺 package.json）: $TARGET"
  exit 1
fi

if [ ! -d "$PATCH_DIR" ]; then
  fail "补丁目录不存在: $PATCH_DIR"
  exit 1
fi

TARGET="$(cd "$TARGET" && pwd)"

echo "========================================"
echo " 应用自定义改动到新版本"
echo "========================================"
info "补丁目录: $PATCH_DIR"
info "目标目录: $TARGET"
echo

# ---------- 备份 ----------
if [ "$BACKUP" = "1" ]; then
  BK="${TARGET}.bak-$(date +%Y%m%d-%H%M%S)"
  info "备份到: $BK"
  cp -a "$TARGET" "$BK"
  ok "备份完成"
  echo
fi

# ---------- 检查工作区是否干净 ----------
if [ -d "$TARGET/.git" ]; then
  if ! git -C "$TARGET" diff --quiet 2>/dev/null; then
    warn "目标目录有未提交改动，建议先提交或备份"
  fi
fi

# ---------- 应用补丁 ----------
APPLIED=()
FAILED=""

for p in "$PATCH_DIR"/*.patch; do
  [ -e "$p" ] || continue
  name="$(basename "$p")"

  echo "----------------------------------------"
  info "应用 $name"

  # 先试 dry-run
  if git -C "$TARGET" apply --check "$p" 2>/dev/null; then
    git -C "$TARGET" apply "$p"
    ok "$name 应用成功"
    APPLIED+=("$name")
  else
    # 尝试三方合并（适用于新版本有改动但可自动合并）
    warn "$name 直接应用失败，尝试三方合并"
    if git -C "$TARGET" apply --3way "$p" 2>/dev/null; then
      ok "$name 三方合并成功"
      APPLIED+=("$name (3way)")
    else
      fail "$name 应用失败"
      # 列出冲突文件
      echo "  冲突/失败的文件:"
      git -C "$TARGET" apply --check "$p" 2>&1 | sed 's/^/    /' || true
      FAILED="$name"
      break
    fi
  fi
  echo
done

# ---------- 结果汇总 ----------
echo "========================================"
if [ -n "$FAILED" ]; then
  fail "流程中断于: $FAILED"
  echo
  echo "已成功应用的补丁:"
  for a in "${APPLIED[@]:-}"; do echo "  ✓ $a"; done
  echo
  echo "处理建议:"
  echo "  1. 打开失败的 .patch 文件，手工对照新版本源码修改"
  echo "  2. 或调整补丁后重试:"
  echo "     git -C $TARGET apply --reject $PATCH_DIR/$FAILED"
  echo "     （生成 .rej 文件，逐个手工解决）"
  exit 1
fi

ok "全部补丁应用完成"
echo
echo "已应用:"
for a in "${APPLIED[@]:-}"; do echo "  ✓ $a"; done
echo
echo "========================================"
echo " 后续步骤"
echo "========================================"
echo "1. 检查 package.json 版本号是否需要更新"
echo "2. 确认新版本的 defaultSetting 是否需要合并新的设置项"
echo "3. 构建验证:"
echo "     cd $TARGET && npm ci && cd android && ./gradlew assembleDebug -PembedBundle=true"
echo "4. 或推送到 GitHub 触发 Actions 构建"
echo
echo "如需回滚，删除目标目录并从备份恢复。"
