# 自定义改动标准流程

> 用途：原作者更新后，用这套流程把我们的改动自动叠加到新版本上
> 位置：`/root/workspace/patchkit/`

---

## 一、这套流程解决什么问题

以前改代码是**一次性手工修改**。原作者一更新，所有改动都得重做一遍，容易漏、容易错。

现在把改动固化成 **5 个补丁文件**。新版本出来后，跑一条命令自动应用，不用再手工改。

---

## 二、目录结构

```
/root/workspace/patchkit/
├── patches/                      # 5 个补丁，按顺序应用
│   ├── 01-source-defect-fix.patch
│   ├── 02-car-fullscreen.patch
│   ├── 03-list-layout.patch
│   ├── 04-font-size.patch
│   └── 05-ci-and-build.patch
├── apply-patches.sh              # 把补丁应用到指定目录
├── sync-upstream.sh              # 自动拉上游 + 应用补丁（一条龙）
└── README.md                     # 本文件
```

---

## 三、补丁说明

| 补丁 | 内容 | 文件数 | 变更行 |
|---|---|---|---|
| `01-source-defect-fix` | 修复原项目缺失的 `preloadLog`/`searchLog` 导出与错误导入路径 | 5 | 14 |
| `02-car-fullscreen` | 车机全屏：隐藏系统栏且高度真正收缩 | 4 | 42 |
| `03-list-layout` | 列表排版：歌名歌手同行、歌名右对齐 | 4 | 135 |
| `04-font-size` | 字体设置：新增列表字号滑块、全局字号改滑块 | 12 | 189 |
| `05-ci-and-build` | CI 工作流、构建脚本、只构建 arm64 | 6 | 419 |

**为什么 01 要单独放最前**：这是原项目自身的 bug，不修的话打包直接失败。必须最先应用。

---

## 四、两种使用方式

### 方式 A：一条命令全自动（推荐）

```bash
cd /root/workspace/patchkit
./sync-upstream.sh
```

它会：
1. 克隆原作者 master 最新版到 `upstream-work/`
2. 自动应用全部 5 个补丁
3. 输出新版本源码位置

指定版本：

```bash
./sync-upstream.sh v26.12.01     # 拉某个 tag
./sync-upstream.sh master        # 默认
```

### 方式 B：只应用补丁（已有源码）

```bash
cd /root/workspace/patchkit
./apply-patches.sh /path/to/新版本源码
```

会自动备份到 `源码目录.bak-时间戳`。不想备份加 `--no-backup`。

---

## 五、冲突处理

新版本改动较大时，补丁可能冲突。脚本会：

1. 先试直接应用
2. 失败则试三方合并（`--3way`）
3. 仍失败则**停止并报告冲突文件**

手工解决：

```bash
git -C /path/to/源码 apply --reject /root/workspace/patchkit/patches/03-list-layout.patch
```

会在源码里生成 `.rej` 文件，标明哪几行没打上。对照 `.rej` 手工改，改完删掉 `.rej` 即可。

---

## 六、已验证

在**纯净的上游代码**（`e819267`，2026-12-02）上测试：

```
✅ 01-source-defect-fix.patch 应用成功
✅ 02-car-fullscreen.patch    应用成功
✅ 03-list-layout.patch       应用成功
✅ 04-font-size.patch         应用成功
✅ 05-ci-and-build.patch      应用成功
```

应用结果与当前成果对比：

```
src 目录      → 完全一致，0 处差异
android 目录  → 完全一致，0 处差异
工作流/脚本   → 完全一致
```

**结论：补丁集能 100% 还原所有改动。**

---

## 七、当前状态

| 项 | 值 |
|---|---|
| 本地基线 | `af96950`（复制自上游） |
| 上游最新 | `e819267`（2026-12-02） |
| 基线 vs 上游 | **完全一致，0 文件差异** |
| 说明 | 原作者目前**还没有新版本**，流程已就绪，等更新后直接用 |

---

## 八、原作者出新版本后的操作

```bash
# 1. 拉新版 + 应用改动
cd /root/workspace/patchkit
./sync-upstream.sh

# 2. 检查结果
cd upstream-work
git diff --stat          # 看应用了哪些改动

# 3. 装依赖并构建
npm ci
cd android
./gradlew assembleDebug -PembedBundle=true
```

或者推送到自己的 GitHub 仓库触发 Actions：

```bash
cd /root/workspace/patchkit/upstream-work
git init && git add -A
git commit -m "同步上游 + 应用自定义改动"
git remote add origin https://github.com/20944/lx-lxwalnut-music-mobile.git
git push -f origin master
```

---

## 九、以后想加新改动

1. 在 `lx-lxwalnut-music-mobile` 里改代码并测试
2. 重新生成补丁：

```bash
cd /root/workspace/lx-lxwalnut-music-mobile
git diff af96950 HEAD -- <改动的文件> > /root/workspace/patchkit/patches/06-新功能.patch
```

3. 或者直接重新生成全部补丁（改 `patches/` 里的文件清单）

---

## 十、补丁里包含的文件清单

```
# 01-source-defect-fix
src/utils/log.ts
src/core/player/player.ts
src/core/search/music.ts
src/utils/musicSdk/qs/musicSearch.js
src/utils/musicSdk/qs/musicDetail.js

# 02-car-fullscreen
src/components/SizeView.tsx
src/core/init/index.ts
src/utils/windowSizeTools.ts
android/app/src/main/java/com/lxwalnut/music/mobile/utils/UtilsModule.java

# 03-list-layout
src/components/OnlineList/ListItem.tsx
src/components/OnlineList/List.tsx
src/screens/Home/Views/Mylist/MusicList/ListItem.tsx
src/screens/Home/Views/Mylist/MusicList/List.tsx

# 04-font-size
src/screens/Home/Views/Setting/settings/Basic/FontSize.tsx
src/screens/Home/Views/Setting/settings/Basic/ListFontSize.tsx
src/screens/Home/Views/Setting/settings/Basic/index.tsx
src/config/defaultSetting.ts
src/config/migrateSetting.ts
src/core/common.ts
src/core/settingSearchIndex.ts
src/types/app_setting.d.ts
src/utils/data.ts
src/components/common/Text.tsx
src/lang/zh-cn.json
src/lang/zh-tw.json

# 05-ci-and-build
.github/workflows/build.yml
scripts/ci-build.sh
docker/android-builder.Dockerfile
.gitignore
android/app/build.gradle
android/gradle.properties
```

---

## 十一、注意事项

**新版本可能带来这些变化，应用补丁后要检查：**

1. **`defaultSetting.ts` 冲突**——新版本若加了新设置项，`04-font-size` 补丁可能冲突。
   解决：手工把我们的 `common.listFontSize` 加回去

2. **`zh-cn.json` / `zh-tw.json` 冲突**——新版本加文案后容易冲突。
   解决：手工把我们的 4 个 key 加回去

3. **`build.gradle` 冲突**——新版本若改了构建配置，`05` 补丁可能冲突。
   重点确认这两行：
   - `universalApk false`
   - `if (project.hasProperty("embedBundle")) { debuggableVariants = [] }`

4. **`log.ts` 冲突**——若原项目后来自己补了 `preloadLog`，`01` 补丁会冲突。
   这时**跳过 01 补丁**即可，说明官方已修好
