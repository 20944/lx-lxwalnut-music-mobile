#!/usr/bin/env bash
#
# Gitee Go / 通用 Linux CI 构建脚本
#
# 设计为「自举式」：在通用镜像（如 ubuntu / debian）上也能跑，
# 缺少的基础工具、Node、JDK、Android SDK 会在此脚本内自动安装，
# 不依赖镜像预先预置任何构建环境。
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
# 可选环境变量：
#   CI_ABI     目标 CPU 架构，默认 arm64-v8a；all 表示全部（gradle.properties 默认）
#   CI_NPM     npm registry，默认使用国内镜像加速

set -euo pipefail

MODE="${1:-debug}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

log() { echo -e "\n==== [ci-build] $* ===="; }

# ---------- 缓存目录 ----------
# Gitee Go 的「构建缓存」会把指定路径打包到 S3，下次运行前解压回来。
# 这里把所有可复用内容集中到仓库内的 .ci-cache/，便于在流水线里只填一个缓存路径。
# 注意：Gitee Go 只在构建成功时才更新缓存。
CACHE_DIR="$ROOT/.ci-cache"
export ANDROID_HOME="$CACHE_DIR/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export GRADLE_USER_HOME="$CACHE_DIR/gradle"
export npm_config_cache="$CACHE_DIR/npm"
mkdir -p "$ANDROID_HOME" "$GRADLE_USER_HOME" "$npm_config_cache"

log "缓存目录：$CACHE_DIR"
if [ -d "$ANDROID_HOME/cmdline-tools" ]; then
  echo "检测到已有 Android SDK 缓存，跳过重复下载"
fi

# ---------- 0. 基础工具 ----------
log "检查基础工具"
# ca-certificates 必须始终确保：curl/wget 访问 dl.google.com、npmmirror.com 依赖它，
# 而通用镜像（如 ubuntu:22.04）可能已带 curl 却没装 ca-certificates，漏装会导致下载直接失败。
need_pkgs=()
for c in wget unzip curl git; do
  command -v "$c" >/dev/null 2>&1 || need_pkgs+=("$c")
done
if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
  need_pkgs+=("ca-certificates")
fi

if [ ${#need_pkgs[@]} -gt 0 ]; then
  echo "需要安装：${need_pkgs[*]}"
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      "${need_pkgs[@]}"
  elif command -v apk >/dev/null 2>&1; then
    apk add --no-cache "${need_pkgs[@]}"
  else
    echo "无法自动安装 ${need_pkgs[*]}，请手动预置到镜像" >&2
    exit 1
  fi
fi
echo "基础工具 OK"

# ---------- 1. Node ----------
log "检查 Node"
if ! command -v node >/dev/null 2>&1; then
  echo "未找到 node，自动安装 Node 18"
  NODE_VER="18.20.4"
  ARCH="$(uname -m)"
  case "$ARCH" in
    x86_64) NODE_ARCH="x64" ;;
    aarch64|arm64) NODE_ARCH="arm64" ;;
    *) echo "不支持的架构：$ARCH" >&2; exit 1 ;;
  esac
  NODE_TAR="node-v${NODE_VER}-linux-${NODE_ARCH}.tar.xz"
  # 优先用国内镜像，失败则回退官方源
  if ! curl -fsSL "https://npmmirror.com/mirrors/node/v${NODE_VER}/${NODE_TAR}" -o /tmp/node.tar.xz; then
    echo "npmmirror 不可用，回退到 nodejs.org"
    curl -fsSL "https://nodejs.org/dist/v${NODE_VER}/${NODE_TAR}" -o /tmp/node.tar.xz
  fi
  tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1
  rm -f /tmp/node.tar.xz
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
  echo "未找到 java，自动安装 JDK 21"
  if command -v apt-get >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openjdk-21-jdk-headless
    JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
  elif command -v apk >/dev/null 2>&1; then
    apk add --no-cache openjdk21-jdk-headless
    JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-21-openjdk}"
  else
    echo "无法自动安装 JDK，请手动预置" >&2
    exit 1
  fi
  export JAVA_HOME
  export PATH="$JAVA_HOME/bin:$PATH"
fi
JAVA_MAJOR="$(java -XshowSettings:properties -version 2>&1 | awk -F'= *' '/java.specification.version/{print $2; exit}')"
if [ "${JAVA_MAJOR%%.*}" -lt 21 ]; then
  echo "需要 JDK >= 21，当前 $JAVA_MAJOR" >&2
  exit 1
fi
echo "JDK $JAVA_MAJOR OK（JAVA_HOME=$JAVA_HOME）"

# ---------- 3. Android SDK ----------
log "检查 Android SDK"
# ANDROID_HOME 已在缓存段设为 $CACHE_DIR/android-sdk，随缓存复用
if [ ! -d "$ANDROID_HOME/cmdline-tools" ]; then
  echo "未检测到 Android SDK，开始安装到 $ANDROID_HOME"
  CMDLINE_TOOLS="$ANDROID_HOME/cmdline-tools/latest"
  mkdir -p "$(dirname "$CMDLINE_TOOLS")"
  CMDLINE_ZIP="commandlinetools-linux-11076708_latest.zip"
  curl -fsSL "https://dl.google.com/android/repository/${CMDLINE_ZIP}" -o /tmp/${CMDLINE_ZIP}
  unzip -q /tmp/${CMDLINE_ZIP} -d "$ANDROID_HOME/cmdline-tools"
  mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$CMDLINE_TOOLS"
  rm -f /tmp/${CMDLINE_ZIP}
else
  echo "使用缓存的 Android SDK：$ANDROID_HOME"
fi

SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [ ! -x "$SDKMANAGER" ]; then
  echo "sdkmanager 不可用：$SDKMANAGER" >&2
  exit 1
fi
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"

log "检查 Android SDK 组件（platform-35 / build-tools 35.0.0 / NDK 26.1.10909125）"
yes | "$SDKMANAGER" --licenses >/dev/null 2>&1 || true
for pkg in "platform-tools" "platforms;android-35" "build-tools;35.0.0" "ndk;26.1.10909125"; do
  if ! "$SDKMANAGER" --list_installed 2>/dev/null | grep -q "$pkg"; then
    echo "安装 $pkg ..."
    "$SDKMANAGER" "$pkg"
  else
    echo "$pkg 已安装（命中缓存）"
  fi
done

# local.properties 指向 SDK，避免 Gradle 找不到 SDK
printf 'sdk.dir=%s\n' "$ANDROID_HOME" > "$ROOT/android/local.properties"

# ---------- 4. npm 依赖 ----------
log "安装 npm 依赖（npm ci，会执行 postinstall patch 脚本）"
CI_NPM="${CI_NPM:-https://registry.npmmirror.com}"
npm config set registry "$CI_NPM"
echo "npm registry：$CI_NPM"
if [ -f package-lock.json ]; then
  # npmmirror 不可用时回退官方源
  if ! npm ci; then
    echo "npmmirror 安装失败，回退到 registry.npmjs.org 重试"
    npm config set registry https://registry.npmjs.org
    npm ci
  fi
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
