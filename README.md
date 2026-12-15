<div align="center">

# 字骨 · Zigu

**平时照常打拼音，顺手习得 98 版五笔的 macOS 原生输入法**

*A pure-Swift native macOS `InputMethodKit` IME that helps everyday Pinyin typists learn **98-edition Wubi** organically — without giving up Pinyin.*

`macOS 14+` · `Swift 5.10` · `Zero Dependencies` · [`GPL-3.0`](LICENSE)

[使用场景](#使用场景一览) · [为什么做字骨](#为什么做字骨) · [核心特性](#核心特性) · [下载与安装](#下载与安装) · [架构概览](#架构概览) · [致谢与借鉴](#致谢与借鉴)

<br />

<img src="docs/assets/scene-breakdown.png" alt="字骨日常拼音输入与随行拆字卡" width="860" />

</div>

## 使用场景一览

### 1. 日常拼音照常打，需要时按 `Tab` / `↓` 展开拆字卡

候选栏默认保持安静收起，绝不抢占视线。遇到感兴趣或拿不准的字，按 `Tab` 或 `↓` 展开单列随行拆字卡：同屏查看 98 版五笔拆解步骤、五区颜色归属、同键字根家族、跳过部件与词码公式；用 `[` / `]` 可在词组内切换聚焦单字。

*(见上方主图：输入 `women` 浏览「我们」时展开「我」的 4 码拆解与 `TR·WU` 词码。)*

### 2. 愿意时点「跟打」，透明词块练手不打断节奏

仅在你主动点击卡片内的「跟打」按钮时进入透明词块练习，整句只挑一个真实词块练手；按 `↓` 可呼出五区着色迷你键盘提示，按错给出同区/跨区方向诊断，随时按 `Space` 直接整句上屏、`Esc` 退出，绝不丢字。

<p align="center">
  <img src="docs/assets/scene-practice.png" alt="字骨透明词块跟打与迷你键盘提示" width="820" />
</p>

### 3. 拆字对照探索器：把「为什么这么拆」一次看懂

系统输入法负责在日常打字里让部件与键位反复重逢，遇到「为什么『我』不能拆成手+戈」「为什么『我们』是 `TRWU` 而不是 `Q+WU`」这类直觉困惑时，一键点书签收藏，稍后在探索器的对照课里彻底弄明白。

<p align="center">
  <img src="docs/assets/scene-explorer.png" alt="字骨五笔拆字探索器对照课" width="840" />
</p>

## 为什么做字骨

字骨的诞生源于两次很具体的触动：

1. **一次「提笔忘字」的尴尬**：前阵子小红书上很火的一个玩法是「让豆包给自己听写」——结果真拿起笔一写，才发现许多平时天天在键盘上敲的常用字，落到纸上竟完全想不起结构。长期只用拼音输入，让我们越来越「认得字、念得出、写不来」。
2. **一次来自「玛嗒玛嗒（MataMata）」的启发**：后来在 X 上刷到有人分享「玛嗒玛嗒（MataMata）——会拼音就能打的日语输入法」，它在日常打拼音的同时顺手把日语读音和字形带到你眼前。那一刻突然想到：**既然打拼音可以顺手学日语，能不能做一个「你照常打拼音，同时顺手教你 98 版五笔」的输入法？**

大多数人放弃学五笔，并不是记不住 25 个键位，而是传统学习路径要求在「完全不会」时就切掉日常拼音输入法——打字速度瞬间归零，很快就会放弃。字骨严格围绕四条边界设计：

| 设计边界 | 核心体验 |
|---|---|
| **打得出来** | 拼音与 98 五笔无缝混输，熟悉哪个字或词就随时敲五笔简码/全码/词码；`Shift` 单按在中/英间两态切换。 |
| **查得明白** | 候选栏默认安静收起；对未核对或存在词表分歧的字绝不编造拆解，对动态整句绝不展示虚假词码。 |
| **记得自然** | 通过「人 / 亻 / 八」「天 / 太 / 大」「明 / 时 / 旧」等同键家族与跨字类比自然沉淀，而非死背字根口诀。 |
| **练不打扰** | 仅主动点击「跟打」才进入词块练习；`Space` 随时整句上屏、`Esc` 随时退出，不劫持日常输入流。 |

## 核心特性

- **纯 Swift 原生零依赖**：基于 `Swift 5.10`、`SwiftUI` 与 `InputMethodKit`（macOS 14+），**零 `librime`、零第三方库依赖**。
- **开箱即用的双语料词库**：内置 20,895 字现代语料字频排序的 98 五笔全量表、3,400+ 人工核对常用字拆解表，以及 45,000 条高频拼音词组与动态规划整句组词引擎。
- **诚实数据门控（Truthful Data Contract）**：严格校验非末位识别码、键名字四连击、词表版本分歧字，以及「凡 UI 标注为词码的编码均可在引擎内真实反查」的数据契约。
- **多宿主会话隔离与安全持久化**：不可变 `Sendable` 共享词库 + 每窗口独立输入会话 + 串行共享学习账本（支持 v1 → v2 自动备份迁移与未知版本只读保护）+ 跨进程文件协调的拆字收藏夹。

### 常用快捷键

| 按键 | 功能 |
|---|---|
| `Shift`（单按） | 在 `中（拼音 / 98 五笔混输）` 与 `英（English）` 之间两态切换 |
| `Tab` / `↓` | 展开或收起单列拆字卡；跟打状态下按 `↓` 切换五区迷你键盘 |
| `[` / `]` | 拆字卡展开时在词组内切换聚焦单字 |
| `0` | 重播当前字的笔画拆解动效 |
| `,` / `.` 或 `-` / `=` | 候选词上一页 / 下一页 |
| `Space` / `Enter` | 上屏当前候选（跟打态按 `Space` 直接整句上屏） |
| `Esc` | 退出跟打态或取消当前输入 |

## 下载与安装

### 方式一：下载预编译 Release（推荐，Apple Silicon）

1. 前往仓库右侧 **Releases** 页面下载最新的 `Zigu-v*-macOS-arm64.zip` 并解压。
2. 将 `Zigu.app` 拷贝至 `~/Library/Input Methods/`。
3. 在「系统设置 → 键盘 → 输入法」中添加「字骨」即可使用。

> 如首次启用被 macOS 提示未签名，可前往「系统设置 → 隐私与安全性」点击「仍要打开」，或在终端执行 `xattr -dr com.apple.quarantine ~/Library/Input\ Methods/Zigu.app`。

### 方式二：从源码构建与安装

系统要求：**macOS 14.0+**、Swift 5.10+（仅需 Xcode Command Line Tools）。

```zsh
swift build
swift test
swift run ZiguSandbox
```

打包并安装为系统输入法（自动签名并安装至 `~/Library/Input Methods/Zigu.app`）：

```zsh
bash scripts/install_ime.sh
```

## 架构概览

项目将核心引擎、UI 呈现、独立沙盒与系统输入法宿主清晰解耦：

| 模块 | 职责 |
|---|---|
| `Sources/ZiguEngine` | 纯 Swift 无 UI 核心层：不可变词库快照（`Lexicon`）、混输检索与排序（`CandidateSearch`）、拼音切分与整句组词（`PinyinSegmenter` / `PhraseDictionary`）、98 词码编码器、教学账本持久化（`LearningStore`）与对照探索器数据（`ExplorerCatalog`）。 |
| `Sources/ZiguUI` | SwiftUI 候选栏、单列定格拆字卡（`BreakdownCardView`）、透明词块跟打（`ChunkPracticeView`）、五区迷你键盘与拆字探索器（`WubiExplorerView`）。 |
| `Sources/ZiguIME` | macOS `IMKServer` / `IMKInputController` 系统输入法封装与无焦点候选浮窗（`NSPanel`）。 |
| `Sources/ZiguSandbox` | 独立 macOS 调试与学习沙盒应用，脱离系统输入法快速验证交互与拆字探索。 |
| `Tests/ZiguEngineTests` | 26 项自动化单元测试与并发写入、账本迁移、词库不变量回归测试。 |

## 致谢与借鉴

字骨的灵感来源、词库基线、矢量笔画演示与 macOS 输入法工程实践离不开以下优秀的开源项目与产品，在此致以诚挚感谢：

| 项目 / 来源 | 协议 | 在字骨中的用途与借鉴 |
|---|---|---|
| **玛嗒玛嗒（MataMata）** | — | 「会拼音就能打的日语输入法」——直接启发了字骨「以已掌握的拼音为桥梁，在日常输入中伴随习得 98 版五笔」的核心产品思路。 |
| **[yanhuacuo/98wubi-tables](https://github.com/yanhuacuo/98wubi-tables)** | Unlicense | 98 版五笔全量单字编码、3,500 常用字核对拆字基线与教学码元校验基线（`wubi98_full.tsv`、`wubi98_verified_common.tsv`、`teaching98.json`）。 |
| **[iDvel/rime-ice（雾凇拼音）](https://github.com/iDvel/rime-ice)** | GPL-3.0 | 精选 `base.dict.yaml` Top 45,000 高频拼音词组与现代词频权重（`pinyin_phrases.tsv`），用于全拼整句组词与五笔四码词库索引。 |
| **[skishore/makemeahanzi（Make Me a Hanzi）](https://github.com/skishore/makemeahanzi)** | Arphic Public License / LGPL | 汉字矢量笔画轮廓数据（`stroke_groups_demo.json`），用于拆字卡的「真笔画拆解」动效演示。 |
| **[Rime / 鼠须管（Squirrel）](https://github.com/rime/squirrel)** 与中文开源输入法社区 | GPL-3.0 | 在 macOS `InputMethodKit` 宿主生命周期管理、无焦点候选浮窗与中文混输体验设计上提供了重要的工程启发。 |
| **Apple InputMethodKit & SwiftUI** | — | 提供 macOS 原生输入法框架与轻量界面渲染能力，使字骨得以以纯 Swift 零外部依赖运行。 |

## 开源协议

本项目采用 **[GNU General Public License v3.0](LICENSE)** 开源协议。如对 98 版拆字核对、数据归属或使用体验有建议，欢迎提交 Issue 或 Pull Request。
