# 字骨 (Zigu)

一款面向 macOS 的「由音入形」五笔伴随学习输入法：平时照常打拼音，在候选栏旁以轻量的**随行拆字卡**展示当前汉字的 **98 版五笔拆解思路、跳过部件、末笔识别码原因与 25 键区位高亮**，并支持一键原地跟打，帮助对抗“提笔忘字”。

## 架构设计

项目刻意将核心引擎与界面解耦，先以独立 macOS SwiftUI 沙盒 App 迭代交互手感，后续直接套入 `InputMethodKit` 无焦点浮窗（`NSPanel`）即可全系统启用：

- `Sources/ZiguEngine`：纯 Swift 引擎层（可插拔词库/拆字表、拼音检索、五笔拆解模型、原地跟打与掌握度状态机）。
- `Sources/ZiguUI`：纯 SwiftUI 候选栏与随行拆字卡组件（五区色标、跳过部件灰显、识别码解释、25 键迷你高亮键盘）。
- `Sources/ZiguSandbox`：本地 macOS 独立调试窗口（后续可无痛替换为 `IMKInputController`）。

## 运行与测试

```bash
swift test
swift run ZiguSandbox
```
