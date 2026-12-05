#!/usr/bin/env bash
#
# Gitee Go / 通用 Linux CI 构建脚本
#
# 用法：
#   1. 调试包（无需签名密钥，用于验证编译是否通过）
#      bash scripts/ci-build.sh debug
#
#   2. Release 包（需要签名，变量由流水线密钥注入）
#      MYAPP_UPLOAD_STORE_FILE=xxx MYAPP_UPLOAD_STORE_PASSWORD=xxx \
#      MYAPP_UPLOAD_KEY_ALIAS=xxx MYAPP_UPLOAD_KEY_PASSWORD=xxx \
#      bash scripts/ci-build.sh release
#
# 依赖环境：Node 18、JDK 21、Android SDK（platform 35 / build-tools 35.0.0）、
# NDK 26.1.10909125、Gradle 8.8（仓库自带 wrapper）。

set -euo pipefail

MODE="${1:-debug}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

log() { echo -e "\n==== [ci-build] $* ===="; }

# ---------- 1. Node ----------
log "检查 Node"
if ! command -v node >/dev/null 2>&1; then
  echo "未找到 node，请先安装 Node 18（见 .nvmrc）" >&2
  exit 1
fi
NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$NODE_MAJOR" -lt 18 ]; then
  echo "需要 Node >= 18，当前 $NODE_MAJOR" >&2
  exit 1
fi
echo "Node $(node -v) OK"

# ---------- 2. JDK ----------
log "检查 JDK"
if ! command -v java >/dev/null 2>&1; then
  echo "未找到 java，请先安装 JDK 21" >&2
  exit 1
fi
JAVA_MAJOR="$(java -XshowSettings:properties -version 2>&1 | awk -F'= *' '/java.specification.version/{print $2; exit}')"
if [ "${JAVA_MAJOR%%.*}" -lt 21 ]; then
  echo "需要 JDK >= 21，当前 $JAVA_MAJOR" >&2
  exit 1
fi
echo "JDK $JAVA_MAJOR OK"

# ---------- 3. Android SDK ----------
log "检查 Android SDK"
ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
export ANDROID_HOME

if [ ! -d "$ANDROID_HOME" ] || [ ! -d "$ANDROID_HOME/cmdline-tools" ]; then
  echo "未检测到 Android SDK，开始安装到 $ANDROID_HOME"
  CMDLINE_TOOLS="$ANDROID_HOME/cmdline-tools/latest"
  mkdir -p "$(dirname "$CMDLINE_TOOLS")"
  TMP_ZIP="$(mktemp -t android-cmdtools-XXXX.zip)"
  wget -q -O "$TMP_ZIP" \
    "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
  unzip -q "$TMP_ZIP" -d "$ANDROID_HOME/cmdline-tools"
  mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$CMDLINE_TOOLS"
  rm -f "$TMP_ZIP"
fi

SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [ ! -x "$SDKMANAGER" ]; then
  echo "sdkmanager 不可用：$SDKMANAGER" >&2
  exit 1
fi

# NDK 与构建工具按需补齐（已装则跳过）
log "安装 Android SDK 组件（platform-35 / build-tools 35.0.0 / NDK 26.1.10909125）"
"$SDKMANAGER" --licenses >/dev/null 2>&1 || true
for pkg in "platforms;android-35" "build-tools;35.0.0" "ndk;26.1.10909125"; do
  if ! "$SDKMANAGER" --list_installed 2>/dev/null | grep -q "$pkg"; then
    echo "安装 $pkg ..."
    "$SDKMANAGER" "$pkg"
  else
    echo "$pkg 已安装"
  fi
done

# ---------- 4. npm 依赖 ----------
log "安装 npm 依赖（npm ci，会执行 postinstall patch 脚本）"
if [ -f package-lock.json ]; then
  npm ci
else
  npm install
fi

# ---------- 5. Gradle 构建 ----------
log "Gradle 构建（$MODE）"
cd "$ROOT/android"
chmod +x ./gradlew

# CI 上不要继承本地 JDK 路径
sed -i '/^org.gradle.java.home=/d' gradle.properties

# ABI 可通过环境变量 CI_ABI 指定，默认只编 arm64-v8a（车机/主流安卓通用，最快最省）
# 例：CI_ABI=arm64-v8a  或  CI_ABI=arm64-v8a,armeabi-v7a  或  CI_ABI=all
CI_ABI="${CI_ABI:-arm64-v8a}"
ABI_ARG=()
if [ "$CI_ABI" != "all" ]; then
  echo "目标架构：$CI_ABI"
  ABI_ARG=("-PreactNativeArchitectures=$CI_ABI")
else
  echo "目标架构：全部（gradle.properties 默认）"
fi

if [ "$MODE" = "release" ]; then
  : "${MYAPP_UPLOAD_STORE_FILE:?缺少 MYAPP_UPLOAD_STORE_FILE}"
  : "${MYAPP_UPLOAD_STORE_PASSWORD:?缺少 MYAPP_UPLOAD_STORE_PASSWORD}"
  : "${MYAPP_UPLOAD_KEY_ALIAS:?缺少 MYAPP_UPLOAD_KEY_ALIAS}"
  : "${MYAPP_UPLOAD_KEY_PASSWORD:?缺少 MYAPP_UPLOAD_KEY_PASSWORD}"
  ./gradlew assembleRelease "${ABI_ARG[@]}" \
    -PMYAPP_UPLOAD_STORE_FILE="$MYAPP_UPLOAD_STORE_FILE" \
    -PMYAPP_UPLOAD_STORE_PASSWORD="$MYAPP_UPLOAD_STORE_PASSWORD" \
    -PMYAPP_UPLOAD_KEY_ALIAS="$MYAPP_UPLOAD_KEY_ALIAS" \
    -PMYAPP_UPLOAD_KEY_PASSWORD="$MYAPP_UPLOAD_KEY_PASSWORD"
else
  # debug 签名用内置 debug keystore，无需密钥
  ./gradlew assembleDebug "${ABI_ARG[@]}"
fi

# ---------- 6. 输出产物 ----------
log "构建产物"
OUT_DIR="android/app/build/outputs/apk"
find "$OUT_DIR" -name '*.apk' -exec ls -lh {} \;
echo "ci-build 完成：$MODE"
