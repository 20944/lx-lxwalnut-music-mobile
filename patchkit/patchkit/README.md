# LX-PATCH 标准流程

> **流程名称：LX-PATCH**
> 含义：lx 定制改动补丁流程（LX Patch Pipeline）
> 作用：原作者更新后，一条命令把我们的改动重新叠加上去

---

## 一、这套流程解决什么

原来改代码是**一次性手工改**。作者一更新，所有改动都要重做，容易漏、容易错。

**LX-PATCH** 把改动固化成补丁文件。新版出来后跑一条命令，自动应用，不用再手工改。

---

## 二、命名说明

| 名称 | 用途 |
|---|---|
| **LX-PATCH** | 整套流程的正式名称 |
| `lx-patch apply` | 把补丁应用到指定目录 |
| `lx-patch sync` | 拉上游新版 + 自动应用 |

补丁文件命名规则：`序号-功能名.patch`，按序号顺序应用。

---

## 三、当前补丁集（基于上游 v26.11.28）

| 补丁 | 功能 | 文件数 | 变更行 |
|---|---|---|---|
| `01-car-fullscreen.patch` | 车机全屏：隐藏系统栏后高度真正归零 | 4 | 44 |
| `02-list-layout.patch` | 列表排版：歌名歌手同行、歌名右对齐 | 2 | 95 |
| `03-font-size.patch` | 字体设置：全局字号滑块 + 列表字号滑块 | 11 | 182 |

**基线版本**：上游 `v26.11.28`（提交 `0ccf1085`，2026-11-28）

---

## 四、目录结构

```
patchkit/
├── patches/
│   ├── 01-car-fullscreen.patch
│   ├── 02-list-layout.patch
│   └── 03-font-size.patch
├── apply.sh          # 应用补丁
├── sync.sh           # 拉上游 + 应用（一条龙）
└── README.md         # 本文件
```

---

## 五、怎么用

### 方式 A：一条命令（推荐）

```bash
cd /root/workspace/patchkit
./sync.sh                 # 拉 master 最新
./sync.sh v26.12.01       # 拉指定 tag
```

流程：
1. 克隆上游到 `patchkit/work/`
2. 自动应用全部补丁
3. 输出源码位置

### 方式 B：只应用补丁

```bash
cd /root/workspace/patchkit
./apply.sh /path/to/源码
```

默认自动备份到 `源码.bak-月日-时分秒`。加 `--no-backup` 跳过。

---

## 六、已验证

在**纯净的 v26.11.28 源码**上测试：

```
✓ 01-car-fullscreen.patch
✓ 02-list-layout.patch
✓ 03-font-size.patch
```

应用结果与手工改动版对比：

```
差异文件数: 0
```

**补丁集能 100% 还原所有改动。**

---

## 七、三项改动的具体内容

### 7.1 车机全屏（01）

**问题**：开启「隐藏状态栏」后，图标消失了但高度还留着，内容没真正铺满。

**修复**：

| 文件 | 改动 |
|---|---|
| `src/components/SizeView.tsx` | `shouldKeepStatusbarHeight()` 改为要求「始终保留高度」开启**且**未隐藏状态栏；`getStatusbarHeight()` 在隐藏时直接返回 0 |
| `src/core/init/index.ts` | 启动恢复高度时加同样判断 |
| `src/utils/windowSizeTools.ts` | 回退分支不再叠加 `StatusBar.currentHeight` |
| `UtilsModule.java` | 导航栏隐藏时改用 `getInsets()` 而非 `getInsetsIgnoringVisibility()`，且不加 `getNavigationBarHeightFromResources` 下限；`resolveBottomInsetPx()` 隐藏时直接返回 0 |

### 7.2 列表排版（02）

**问题**：歌名在上、歌手在下，两行占地方。

**修复**：

- `itemInfo` 改 `flexDirection: 'row'`
- 左侧 `listItemMeta`：音质标签 + 歌手
- 右侧 `listItemNameWrap`：歌名，`textAlign: 'right'`

涉及两个文件：
- `src/components/OnlineList/ListItem.tsx`（在线列表）
- `src/screens/Home/Views/Mylist/MusicList/ListItem.tsx`（本地列表）

### 7.3 字体设置（03）

**原来**：只有 4 档选择（80%/90%/100%/110%），且需重启。

**现在**：

| 设置项 | 范围 | 步长 | 效果 |
|---|---|---|---|
| 全局字体大小 | 70%–140% | 5% | 实时生效，不用重启 |
| 列表字体大小 | 13–28 | 1 | 只影响歌曲列表 |

**关键改动**：
- `FontSize.tsx` 从 `SelectItem` 改为 `Slider`
- 新增 `ListFontSize.tsx`
- `Text.tsx` 加 `useFontSize()` 订阅，字号变化立即重绘
- `data.ts` 字号范围放宽到 0.7–1.4
- `migrateSetting.ts` 补 `listFontSize` 默认值迁移

---

## 八、冲突怎么处理

新版本改动大时补丁会冲突。脚本会：

1. 先试直接应用
2. 失败试三方合并（`--3way`）
3. 仍失败则**停止并报告**

手工解决：

```bash
cd /path/to/源码
git apply --reject /root/workspace/patchkit/patches/02-list-layout.patch
```

会生成 `.rej` 文件标出没打上的行，手工改完后删掉 `.rej`。

---

## 九、常见冲突点与处理

| 补丁 | 易冲突文件 | 原因 | 处理 |
|---|---|---|---|
| 01 | `SizeView.tsx` | 作者改了状态栏逻辑 | 对照 `.rej` 手工加回隐藏判断 |
| 02 | `ListItem.tsx` | 作者调整了列表结构 | 手工把歌名移到右侧容器 |
| 03 | `zh-cn.json` / `zh-tw.json` | 作者加了新文案 | 手工补 4 个 key |
| 03 | `defaultSetting.ts` | 作者加了新设置项 | 手工加 `'common.listFontSize': 17` |

**特别提醒**：如果作者后来自己修了某个问题（比如已支持字号滑块），对应补丁可以**跳过不应用**。

---

## 十、以后想加新改动

1. 在 `lx-base-261128`（或当前工作版）里改代码并测试
2. 生成新补丁：

```bash
cd /root/workspace
diff -u lx-pure-261128/路径/文件 lx-base-261128/路径/文件 \
  > patchkit/patches/04-新功能.patch
```

3. 记得修改 diff 头部的路径为 `a/` 和 `b/` 前缀

---

## 十一、完整工作流示例

```bash
# 1. 作者发新版本
cd /root/workspace/patchkit
./sync.sh                    # 自动拉最新 + 应用改动

# 2. 检查
cd work
git diff --stat              # 看应用了哪些

# 3. 构建
npm ci
cd android
./gradlew assembleDebug -PembedBundle=true

# 4. 或推送触发 Actions
git init && git add -A
git commit -m "同步上游 + LX-PATCH"
git remote add origin https://github.com/20944/lx-lxwalnut-music-mobile.git
git push -f origin master
```

---

## 十二、版本记录

| 日期 | 基线 | 补丁数 | 说明 |
|---|---|---|---|
| 2026-12-06 | v26.11.28 | 3 | 首次建立 LX-PATCH 流程 |
