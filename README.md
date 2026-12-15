# 字骨 (Zigu)

一款面向 macOS 的原生 **98 版五笔伴随学习输入法**——平时照常打拼音，在需要时展开克制的随行拆字卡，以「打中学、查得明、练不打扰」的方式自然习得五笔，对抗长期纯拼音输入带来的「提笔忘字」。

> **Zigu** is a pure-Swift (`macOS 14+`, zero third-party dependencies) native `InputMethodKit` IME that helps everyday Pinyin typists learn **98-edition Wubi** organically through mixed Pinyin + Wubi input, truthful character decomposition cards, optional inline chunk practice, and a contrast-based learning explorer.

## 为什么做字骨（Origin Story & Core Idea）

字骨的诞生源于两次很具体的触动：

1. **一次「提笔忘字」的尴尬**：前阵子小红书上很火的一个玩法是「让豆包给自己听写」——结果真拿起笔一写，才发现许多平时天天在键盘上敲的常用字，落到纸上竟完全想不起结构。长期只用拼音输入，让我们越来越「认得字、念得出、写不来」。
2. **一次来自「玛嗒玛嗒（MataMata）」的启发**：后来在 X 上刷到有人分享「玛嗒玛嗒（MataMata）——会拼音就能打的日语输入法」，它在日常打拼音的同时顺手把日语读音和字形带到你眼前。那一刻突然想到：**既然打拼音可以顺手学日语，能不能做一个「你照常打拼音，同时顺手教你 98 版五笔」的输入法？**

大多数人放弃学五笔，并不是记不住 25 个键位，而是传统学习路径要求在「完全不会」时就切掉日常拼音输入法——打字速度瞬间归零，很快就会放弃。

字骨换了一种思路：**不打断日常表达，把每一次真实输入变成顺手可见的拆字窗口**。产品严格围绕四条边界设计：

1. **打得出来**：拼音与 98 五笔无缝混输，日常照常打拼音，熟悉某个字或词后随时直接敲五笔一/二/三级简码、全码或四码词组；Shift 单按在中/英之间两态切换。
2. **查得明白**：候选栏默认保持安静收起，绝不抢占视线。按 `Tab` 或 `↓` 展开单列随行拆字卡，展示该字的 98 五笔拆解步骤、同键字根家族、跳过部件与末笔识别码原理；对未核对或存在词表分歧的字绝不编造确定性解释，对无法反查的动态整句绝不展示虚假词码。
3. **记得自然**：在真实输入中通过「人 / 亻 / 八」「天 / 太 / 大」「明 / 时 / 旧」等跨字类比与同键家族，让部件与键位的联系自然沉淀，而不是死背字根表口诀。
4. **愿意时练一下**：仅在用户主动点击「跟打」时进入透明跟打（整句只练一个真实词块），按错时给出同区/跨区方向诊断，随时按空格跳过或按 `Esc` 退出，整句原样上屏、绝不丢字。

## 主要特性

- **纯 Swift 原生实现**：基于 `Swift 5.10`、`SwiftUI` 与 `InputMethodKit`（macOS 14+），**零 `librime`、零第三方库依赖**。
- **开箱即用的双语料词库**：内置 20,895 字现代语料字频排序的 98 五笔全量表、3,400+ 人工核对常用字拆解表，以及 45,000 条高频拼音词组与动态规划整句组词引擎。
- **诚实数据门控（Truthful Data Contract）**：严格校验非末位识别码、键名字四连击、词表版本分歧字，以及「凡 UI 标注为词码的编码均可在引擎内真实反查」的数据契约。
- **多宿主会话隔离与安全持久化**：不可变 `Sendable` 共享词库 + 每窗口独立输入会话 + 串行共享学习账本（支持 v1 → v2 自动备份迁移与未知版本只读保护）+ 跨进程文件协调的拆字收藏夹。
- **拆字对照探索器（Contrast Explorer）**：围绕初学者最真实的困惑（「为什么『我』不能拆成手+戈」「为什么『我们』是 TRWU 而不是 Q+WU」「『门』为什么在 U 键」等）提供交互式对照课。

## 架构概览

项目将核心引擎、UI 呈现、独立沙盒与系统输入法宿主清晰解耦：

- `Sources/ZiguEngine`：纯 Swift 无 UI 依赖核心层，包含不可变词库快照（`Lexicon`）、混输检索与排序（`CandidateSearch`）、拼音音节切分与整句组词（`PinyinSegmenter` / `PhraseDictionary`）、98 五笔词码编码器（`WubiPhraseCodec`）、轻量教学账本与持久化（`LearningPolicy` / `LearningStore`）以及探索器对照课与收藏存储（`ExplorerCatalog`）。
- `Sources/ZiguUI`：SwiftUI 候选栏、单列定格拆字卡（`BreakdownCardView`）、透明词块跟打（`ChunkPracticeView`）、五区地图与拆字探索器（`WubiExplorerView`）。
- `Sources/ZiguIME`：macOS `IMKServer` / `IMKInputController` 系统输入法封装与无焦点候选浮窗（`NSPanel`）。
- `Sources/ZiguSandbox`：独立 macOS 调试与学习沙盒应用，便于脱离系统输入法快速验证交互与拆字探索。
- `Tests/ZiguEngineTests`：26 项自动化单元测试与并发/迁移/词库不变量回归测试。

## 构建、测试与安装

系统要求：**macOS 14.0+**、Swift 5.10+（仅需 Xcode Command Line Tools 即可构建与运行测试）。

```zsh
swift build
swift test
swift run ZiguSandbox
```

打包并安装为系统输入法（安装至 `~/Library/Input Methods/Zigu.app`）：

```zsh
bash scripts/install_ime.sh
```

安装完成后，在「系统设置 → 键盘 → 输入法」中添加「字骨」即可使用。

## 致谢与借鉴（Acknowledgments & References）

字骨的词库基线、矢量笔画演示与 macOS 输入法工程实践离不开以下优秀的开源项目与社区资源，在此致以诚挚感谢：

| 项目 / 来源 | 协议 | 在字骨中的用途与借鉴 |
|---|---|---|
| **玛嗒玛嗒（MataMata）** | — | 「会拼音就能打的日语输入法」——直接启发了字骨「以已掌握的拼音为桥梁，在日常输入中伴随习得 98 版五笔」的核心产品思路。 |
| **[yanhuacuo/98wubi-tables](https://github.com/yanhuacuo/98wubi-tables)** | Unlicense | 98 版五笔全量单字编码、3,500 常用字核对拆字基线与教学码元校验基线（`wubi98_full.tsv`、`wubi98_verified_common.tsv`、`teaching98.json`）。 |
| **[iDvel/rime-ice（雾凇拼音）](https://github.com/iDvel/rime-ice)** | GPL-3.0 | 精选 `base.dict.yaml` Top 45,000 高频拼音词组与现代词频权重（`pinyin_phrases.tsv`），用于全拼整句组词与五笔四码词库索引。 |
| **[skishore/makemeahanzi（Make Me a Hanzi）](https://github.com/skishore/makemeahanzi)** | Arphic Public License / LGPL | 汉字矢量笔画轮廓数据（`stroke_groups_demo.json`），用于拆字卡的「真笔画拆解」动效演示。 |
| **[Rime / 鼠须管（Squirrel）](https://github.com/rime/squirrel)** 与中文开源输入法社区 | GPL-3.0 | 在 macOS `InputMethodKit` 宿主生命周期管理、无焦点候选浮窗与中文混输体验设计上提供了重要的工程启发。 |
| **Apple InputMethodKit & SwiftUI** | — | 提供 macOS 原生输入法框架与轻量界面渲染能力，使字骨得以以纯 Swift 零外部依赖运行。 |

## 开源协议（License）

本项目采用 **[GNU General Public License v3.0](LICENSE)** 开源协议。如对本项目中的数据归属、98 版拆字核对或开源许可有建议，欢迎提交 Issue 或 Pull Request。
