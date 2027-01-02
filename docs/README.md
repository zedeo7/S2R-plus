# S2R+ 文档

本目录包含 S2R+ 的治理、规范、设计与实施文档。原始方案保留在设计档案中；需要裁决新问题时，以项目章程、兼容性规范、架构契约和已接受的 ADR 为准，并同步修订受影响的文档。

## 推荐阅读顺序

1. [项目章程](charter.md)：为什么做、做什么、不做什么、如何判定成功。
2. [兼容性规范](compatibility.md)：兼容等级、能力记录、语料加权指标与容差。
3. [架构契约](architecture.md)：分层、包边界、状态模型、扩展机制和诊断。
4. [工作流](workflow.md)：从语料发现到发布与复测的端到端流程，以及 GitHub 协作方式。
5. [路线图](roadmap.md)：M0–M4 主线里程碑、阶段交付与退出条件。
6. [后续开发步骤](future-development.md)：M5–M8、阶段 13–20 的延伸路线、依赖与退出条件。
7. [决策记录](decisions/)：已接受的命名与指标等架构决策。
8. [原始研究与实施基线](design/stata-compatible-r-runtime.md)：历史背景与原始工作方案。现行产品定位见 [ADR-0003](decisions/0003-r-first-analysis-system.md)。
9. [M1 原型运行时规格](specs/m1-runtime.md)：设计审查、运行范围、数值验证和固化清单。
10. 阶段 3 数据管理规格：[append](specs/append.md)、[merge](specs/merge.md) 和 [reshape](specs/reshape.md)。
11. [零基础数据分析系统产品路线图](product-roadmap.md)：用户工作流、产品交付、完整替代与可用性验收。
12. [零基础分析原型规格](specs/beginner-workbench.md)：本地工作台的导入、清洗、分析、导出和验收数据。
13. [多来源开发步骤](multi-source-roadmap.md)：阶段 21–28 的 SPSS、SAS 数据导入、源码兼容、统一工作台和发布验收。
14. [数据整理命令规格](specs/data-shaping.md)：`count`、`sort`、`keep` 和 `drop` 的语法、排序、元数据与诊断。
15. [原生摘要内核 ADR](decisions/0006-native-summary-kernel.md) 与 [基准结果](benchmarks/summary-kernel.md)：可选 C/SSE2 内核、纯 R 回退和实测限制。
16. [推进进度与流程](progress.md)：可打钩的里程碑流程图、阶段清单与当前版本状态。
17. [M1 语言契约与 M2 阶段验收](specs/m1-m2-runtime.md)，包含 DTA 边界、文件、控制流和估计证据索引。

## 文档约定

- 规范性文档使用稳定的一级至三级标题层级和 YAML front matter，便于 DSH/文档解析器识别。
- 新文档须有唯一 `doc_id`、版本、状态、语言；architectural decision 使用 ADR 编号。
- 状态取值：`draft`（草案）、`accepted`（已接受）、`superseded`（被取代）、`archived`（仅存档）。
- 原始方案中的 `SCR` 是运行时与历史代号，`scr*` 是当时的包名；新规范统一使用 S2R+ 与 `s2r*`，对应关系见 [ADR-0001](decisions/0001-naming.md)。
- “兼容”只按 [兼容性规范](compatibility.md) 中定义的目标等级、版本与证据陈述；不得用命令数量替代语料加权指标。
- 外部资料只记录来源、事实性结论和独立整理后的规范，不复制 Stata 手册、帮助文本、专有数据或商业 ado。

## 维护规则

- 修改范围、硬边界或 KPI 时，同时更新章程、兼容性规范和受影响的 ADR。
- 修改包边界、公共入口或依赖方向时，先提交 ADR，再修改架构文档和路线图。
- 每个兼容性实现变更须提供规格、测试、兼容性记录和文档证据；流程见 [工作流](workflow.md)。
- 不直接手改 `CHANGELOG.md` 的已发布版本；未发布变更放入 `Unreleased`。
