# Android 构建镜像：Gitee Go / 任意 CI 使用
#
# 已预置本项目全部构建依赖，避免每次流水线重新下载 SDK/NDK（首次约 20-40 分钟）。
# 构建镜像：
#   docker build -f docker/android-builder.Dockerfile -t lx-music-android-builder:1 .
# 推送到镜像仓库后，在 Gitee Go 任务里指定该镜像即可。

FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# ---- 基础工具 ----
RUN apt-get update && apt-get install -y --no-install-recommends \
        openjdk-21-jdk-headless \
        curl wget unzip zip git ca-certificates \
        python3 make g++ \
    && rm -rf /var/lib/apt/lists/*

ENV JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
ENV PATH=$JAVA_HOME/bin:$PATH

# ---- Node 18（.nvmrc 指定）----
ENV NODE_VERSION=18.20.4
RUN curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" \
        -o /tmp/node.tar.xz \
    && tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 \
    && rm /tmp/node.tar.xz \
    && node -v && npm -v

# ---- Android SDK ----
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH=$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH

RUN mkdir -p "$ANDROID_HOME/cmdline-tools" \
    && wget -q -O /tmp/cmdtools.zip \
        "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" \
    && unzip -q /tmp/cmdtools.zip -d "$ANDROID_HOME/cmdline-tools" \
    && mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest" \
    && rm /tmp/cmdtools.zip

# 版本与 android/build.gradle 保持一致
RUN yes | sdkmanager --licenses > /dev/null 2>&1 || true
RUN sdkmanager \
        "platform-tools" \
        "platforms;android-35" \
        "build-tools;35.0.0" \
        "ndk;26.1.10909125" \
        "cmake;3.22.1"

# ---- Gradle 缓存目录 ----
ENV GRADLE_USER_HOME=/opt/gradle-home
RUN mkdir -p "$GRADLE_USER_HOME"

WORKDIR /workspace
CMD ["/bin/bash"]
