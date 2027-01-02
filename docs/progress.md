---
title: S2R+ 推进进度与流程
doc_id: s2r-progress
version: 0.1.1
status: draft
language: zh-CN
last_updated: 2027-01-02
---

# S2R+ 推进进度与流程

本页用可打钩的流程图展示当前推进位置。**当前版本：v0.1.1（2027-01-02）。** 状态以 [路线图](roadmap.md)、[GitHub 里程碑](https://github.com/zedeo7/S2R-plus/milestones) 和阶段 issue 的证据为准；本页只做汇总，不替代各阶段的退出条件。

图例：✅ 已完成 · 🟡 进行中 · ⬜ 尚未开始。

```mermaid
flowchart TD
    subgraph TECH["技术主线"]
        M0["✅ M0 · 基础与边界<br/>阶段 0 · v0.1.0"] --> M1["🟡 M1 · 端到端原型<br/>阶段 1 已交付 · 阶段 2 进行中"]
        M1 --> M2["🟡 M2 · 数据、原语与估计<br/>阶段 3–5 首批子集已交付"]
        M2 --> M3["⬜ M3 · ado、内容与 Mata<br/>阶段 6–8"]
        M3 --> M4["⬜ M4 · 输出、兼容性与发布<br/>阶段 9–12"]
        M4 --> M5["⬜ M5–M8 · 后续深化<br/>阶段 13–20"]
        M5 --> M9["⬜ M9–M12 · 多来源<br/>阶段 21–28 · SPSS / SAS"]
    end
    subgraph PRODUCT["产品线"]
        W["✅ 入门工作台原型<br/>导入 · 清洗 · 分析 · 报告 · v0.1.1"] --> P["⬜ 工作台产品化<br/>项目保存 · 安装器 · 可用性验收"]
    end
    M2 --> W
    classDef done fill:#d1fae5,stroke:#047857,color:#064e3b;
    classDef doing fill:#fef3c7,stroke:#b45309,color:#78350f;
    classDef todo fill:#f1f5f9,stroke:#94a3b8,color:#334155;
    class M0,W done;
    class M1,M2 doing;
    class P,M3,M4,M5,M9 todo;
```

## 版本与发布

- [x] v0.1.0：项目基础与工作流（2027-01-01）
- [x] v0.1.1：运行时代码原型、数据管理首批子集、入门工作台、两组比较与原生摘要内核（2027-01-02）

## 阶段清单

### M0 · 基础与边界（阶段 0）— ✅ 已交付

- [x] 项目章程、架构契约、兼容性规范、许可证和硬边界
- [x] 工作流、路线图、仓库检查、CI、issue 表单与 PR 模板

### M1 · 端到端原型（阶段 1–2）— 🟡 进行中

- [x] 阶段 1 最小垂直切片：五个 R 包、本地 DTA、宏展开、`generate/replace`、`summarize`、`regress`、`predict` 与结构化诊断
- [ ] 阶段 2 解析器与运行时固化（[#4](https://github.com/zedeo7/S2R-plus/issues/4)）

### M2 · 数据、原语与估计（阶段 3–5）— 🟡 进行中

- [x] 本地 DTA 14 读写与标签、显示格式、notes、扩展缺失往返
- [x] `append`、`merge`、`reshape` 与 `count`、`sort`、`keep`、`drop` 的首批子集
- [x] 无权重 `summarize`（可选 C + SSE2 内核与纯 R 回退）、`regress`、`predict` 与结果对象
- [ ] 阶段 3 其余数据模型与 I/O 范围（[#5](https://github.com/zedeo7/S2R-plus/issues/5)）
- [ ] 阶段 4 原语命令集，如 `rename`、`recode`、`egen`、`bysort`（[#6](https://github.com/zedeo7/S2R-plus/issues/6)）
- [ ] 阶段 5 估计框架与 `logit`、`ttest`、`tabulate` 等（[#7](https://github.com/zedeo7/S2R-plus/issues/7)）；工作台 Welch 比较不计作运行时 `ttest` 已实现

### 产品线 — 🟡 原型已交付，产品化未开始

- [x] 入门工作台原型：CSV/DTA 导入、清洗预览与撤销、摘要、OLS、Welch 两组比较、箱线图、HTML 报告与 CSV 下载
- [x] 可选原生摘要内核、正确性测试与可复现基准（[ADR-0006](decisions/0006-native-summary-kernel.md)、[基准记录](benchmarks/summary-kernel.md)）
- [ ] 工作台产品化：项目保存、安装器、电子表格导入、可用性基线与完整操作回放

### 后续阶段 — ⬜ 尚未开始

- [ ] M3：ado 解释器与包管理、内容兼容、Mata 子集（阶段 6–8，[#8](https://github.com/zedeo7/S2R-plus/issues/8)–[#10](https://github.com/zedeo7/S2R-plus/issues/10)）
- [ ] M4：图形与输出、兼容性数据库、测试与发布自动化、治理与扩展（阶段 9–12，[#11](https://github.com/zedeo7/S2R-plus/issues/11)–[#14](https://github.com/zedeo7/S2R-plus/issues/14)）
- [ ] M5–M8：可信执行、深度分析、生态与规模、迁移体验（阶段 13–20，[#15](https://github.com/zedeo7/S2R-plus/issues/15)–[#22](https://github.com/zedeo7/S2R-plus/issues/22)）
- [ ] M9–M12：SPSS/SAS 多来源导入、源码切片与统一工作台（阶段 21–28）

## 更新方式

- 每完成一项或一个阶段，先确认对应阶段 issue 的退出条件与证据，再在 `docs/progress.md` 和 [README](../README.md) / [README.en.md](../README.en.md) 的流程图中把对应节点改为 `✅`，并勾选本页清单。
- 只完成部分范围时保持节点为 `🟡`，把已完成子项写成 `- [x]`，未完成范围保持 `- [ ]`，并更新版本号与日期。
- 目标文件名、图形结构和图例保持中英文同步；若路线图调整阶段或里程碑，先更新 [路线图](roadmap.md)，再同步本页和两个 README。
