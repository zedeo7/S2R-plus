# S2R+

[![Repository checks](https://github.com/zedeo7/S2R-plus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zedeo7/S2R-plus/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

**以 R 为宿主，面向纯 Stata 源码生态的高覆盖兼容运行时。**

> [!IMPORTANT]
> 当前状态为 **Pre-alpha / M1 进行中**。本仓库包含可从源码安装的 R 原型，覆盖从本地 `.do` 和 `.dta` 到摘要、回归及预测的首条流程。语法范围、验证证据和后续工作见 [M1 规格](docs/specs/m1-runtime.md)。

## 项目要解决的问题

大量研究流程以纯 Stata 源码（`.do`、`.ado`）表达，数据存放在 `.dta` 中。迁移到 R 时，逐条改写命令既昂贵，又容易丢失宏、版本差异、估计后流程和错误语义。S2R+ 的目标不是复刻 Stata 产品，也不是封装 Stata 进程，而是用纯 R 构建一个**源码兼容运行时**：

> 在不启动 Stata、不调用 Stata C API、不加载 Stata 插件的前提下，让尽可能多的纯 Stata 源码工作流保持其原有语义并得到可解释的执行结果。

## 核心路线

1. **ado 解释器优先。** 大量用户命令本身就是 `.ado` 源码；能解释它们，比逐个重写命令更接近“最大限度兼容”。
2. **语言解释器优先于命令堆叠。** 自行实现宏展开、表达式求值、控制流、`if/in/by`、`quietly/capture` 和作用域，不把 Stata 源码直接翻译成 R 代码后交给 `eval(parse())`。
3. **语料驱动优先级。** 用有许可的真实 `.do`、`.ado` 与 SSC 包元数据决定先补哪些原语、命令和选项，而不是按命令数量排优先级。
4. **版本化语义。** 每个命令与选项都记录适用版本、兼容等级、依赖、测试状态和失败原因，并支持 `version` 与 `set version`。
5. **可诊断的不支持。** 对失败给出精确阶段、原因、依赖类型和迁移建议；“不支持”不能是一句模糊报错。

## 运行原型

在仓库根目录运行以下 R 代码（R 4.2 或更高版本）。用自己的兼容脚本路径替换 `analysis.do`，并将脚本引用的数据放在相应路径。

```r
install.packages("haven", repos = "https://cloud.r-project.org")
for (package in c("s2rparser", "s2rdta", "s2rruntime", "s2rcmds", "s2r")) {
  install.packages(file.path("packages", package), repos = NULL, type = "source")
}
result <- s2r::s2r_do("analysis.do")
result$diagnostics
```

输入为本地 UTF-8 do 文件。`use` 的相对路径以 R 当前工作目录为基准。成功时可从 `result$data`、`result$r` 和 `result$e` 获取数据、摘要和估计结果。用 `Rscript tools/check_r_packages.R` 可在已安装 `haven` 和 `testthat` 的环境里复跑合成验收流程。

R 侧可用 `s2rdta::s2r_write_dta(result$data, "output.dta")` 导出数据，默认保留已存在的同名文件。

后续目标 API 包括 `s2r_repl()`、`s2r_install_ado()` 和 `s2r_compat_report()`。命名见 [ADR-0001](docs/decisions/0001-naming.md)。

## 硬边界

| 边界 | 处理策略 |
|---|---|
| 二进制插件 `.plugin` | 依赖 Stata 内核 ABI，纯 R 不加载；有独立 C 源码时可另编译为 R 扩展，否则明确标记不支持。 |
| 完整 Mata | 只实现可验证的 Mata 子集；类、指针、外部库和复杂内核交互明确标记。 |
| 专有内容分发 | 不内置 Stata 自带数据、手册、SMCL 帮助或商业 ado；只兼容格式和用户本地合法内容。 |
| 逐像素图形 | 生成等价的绘图对象和绘图数据，不追求与 Stata 图形引擎逐像素一致。 |
| 逐位随机数 | 默认不承诺；随机数流作为单独立项处理，并明确标记其语义。 |

## 运行时架构

完整契约见 [架构文档](docs/architecture.md)。R 包按依赖方向拆分，运行时通过注册表调度内置 R 命令与 ado 源码命令。

| R 包 | 职责 |
|---|---|
| `s2rparser` | `.do` 前端、宏预处理、词法、语法、AST 与源码定位 |
| `s2rdta` | `.dta` 读写、`s2r_data`、值标签、变量标签、format、notes |
| `s2rruntime` | 表达式求值、命令调度、会话状态、错误码、日志、版本化语义 |
| `s2rcmds` | 数据管理与核心统计命令 |
| `s2rado` | ado 解释器、`program define`、`syntax`、`adopath`、源码包安装 |
| `s2rmata` | Mata 子集 |
| `s2rgraph` | 图形对象与绘图数据导出 |
| `s2rcompat` | 兼容性数据库、兼容报告、迁移诊断 |
| `s2rtest` | 语料回归、数值基准、模糊测试 |
| `s2r` | 用户入口与 meta 包 |

## 路线图

| 里程碑 | 覆盖阶段 | 目标 |
|---|---|---|
| M0 基础与边界 | 阶段 0 | 章程、边界、KPI、许可证和工作流就绪。**已交付（[v0.1.0](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.0)）。** |
| M1 端到端原型 | 阶段 1–2 | 跑通解析、宏展开、最小数据与统计命令的垂直切片，并固化解析器与运行时。**进行中。** |
| M2 数据、原语与估计 | 阶段 3–5 | 数据管理、`merge/append/reshape`、估计框架和高频统计命令。**已开始本地 DTA 读写。** |
| M3 ado、内容与 Mata | 阶段 6–8 | ado 解释器、包安装与静态诊断、SMCL 帮助、Mata 子集。 |
| M4 输出、兼容性与发布 | 阶段 9–12 | 图形、兼容性报告、测试体系、性能与 1.0 准备。 |
| M5 可信执行基线 | 阶段 13–15 | 版本差分与迁移诊断、可复现运行包、不可信 ado 的权限模型。**后续规划。** |
| M6 深度分析与出版输出 | 阶段 16–17 | 估计与推断能力深化、可发表图形与表格工作流。**后续规划。** |
| M7 生态与规模 | 阶段 18–19 | 受管 SSC 供应链与兼容加速器、规模与性能后端。**后续规划。** |
| M8 迁移体验与生态认证 | 阶段 20 | 迁移工作台、编辑器/Notebook 集成、扩展 API 与认证。**后续规划。** |

各阶段交付与退出条件见 [路线图](docs/roadmap.md)，日常执行方式见 [工作流](docs/workflow.md)。阶段 issue 与里程碑用于跟踪实施，不从“支持命令个数”推断兼容率。

阶段 13–20 的深化步骤、依赖关系与退出条件见 [后续开发步骤](docs/future-development.md)；它们不改变阶段 0–12 的主线门槛或硬边界。

## 仓库导航

| 文档 | 用途 |
|---|---|
| [原始研究与实施基线](docs/design/stata-compatible-r-runtime.md) | 完整方案原文，保留 `SCR` 与 `scr*` 历史命名。 |
| [项目章程](docs/charter.md) | 使命、范围、成功指标、治理和许可证策略。 |
| [架构契约](docs/architecture.md) | 分层、包边界、依赖方向、会话状态和诊断模型。 |
| [兼容性规范](docs/compatibility.md) | 兼容等级、能力记录、语料加权指标、容差和报告字段。 |
| [工作流](docs/workflow.md) | 从语料发现到规格、实现、验证、发布和复测的端到端流程。 |
| [路线图](docs/roadmap.md) | M0–M4 主线里程碑、13 个阶段与退出条件。 |
| [后续开发步骤](docs/future-development.md) | M5–M8 与阶段 13–20 的延伸开发步骤、依赖和验收标准。 |
| [ADR-0001](docs/decisions/0001-naming.md) | S2R+、SCR 与 `s2r*` 包命名空间。 |
| [ADR-0002](docs/decisions/0002-compatibility-metric.md) | 语料加权兼容率的工作定义与防止指标失真的规则。 |
| [包规划](packages/README.md) | R 包目录约定与当前实现状态。 |
| [语料规范](corpus/README.md) | 语料来源、许可证清单、权重和可复现性要求。 |
| [贡献指南](CONTRIBUTING.md) | 研究、规格、代码和文档贡献的提交与评审要求。 |
| [变更记录](CHANGELOG.md) | 版本与重要变更。 |

## 参与贡献

S2R+ 同时需要语言规范研究、语料整理、ado 兼容性分析、测试基准、文档和 R 实现。开始之前请阅读 [贡献指南](CONTRIBUTING.md)；兼容性缺口请使用仓库的兼容性 issue 表单，缺陷请使用缺陷表单。

## 许可证与声明

本项目原创代码与文档采用 [Apache License 2.0](LICENSE)。提交贡献前请确认你有权按相同许可证授权，并且不包含 Stata 专有内容。

S2R+ 是独立的非官方兼容实现，与 StataCorp LLC 无隶属、合作或背书关系。“Stata”是其权利人的商标，本项目仅在说明兼容目标时作事实性指称。详见 [NOTICE](NOTICE) 与 [SECURITY.md](SECURITY.md)。
