---
title: 纯 R 的 Stata 兼容运行时：最大限度兼容 Stata 的研究与工作方案
doc_id: scr-stata-compatible-r-runtime
version: 1.0
status: draft
language: zh-CN
document_type: research-and-implementation-plan
tags:
  - Stata
  - R包
  - 兼容运行时
  - DSL
  - ado解释器
  - 可复现研究
audience:
  - R开发者
  - Stata用户
  - 研究软件工程师
  - 文档解析器/DSH
compatibility_goal: 在不使用 Stata 内核的前提下，以 R 包形态实现高覆盖的纯 Stata 源码生态兼容运行时
non_goals:
  - 不调用 Stata 可执行文件
  - 不调用 Stata C API
  - 不加载 Stata 二进制插件
  - 不复制分发 Stata 专有数据、手册和商业 ado
  - 不承诺逐像素图形和逐位随机数一致
---

> 归档说明：本文是 S2R+ 的原始研究与实施基线，保留原始 `SCR` / `scr*` 名称。当前对外项目名、仓库 slug、R 包命名空间与核心指标工作定义分别见 [ADR-0001](../decisions/0001-naming.md) 和 [ADR-0002](../decisions/0002-compatibility-metric.md)。除这些决策外，本文的范围、边界、架构和阶段划分继续作为实施基线。

# 纯 R 的 Stata 兼容运行时：最大限度兼容 Stata 的研究与工作方案

## 0. 机器可读摘要

```yaml
project_name: SCR
project_full_name: Stata-Compatible Runtime
host_language: R
target: 纯 Stata 源码生态的高覆盖兼容运行时
core_leverage:
  - 语言解释器
  - ado 源码解释器
  - 最小原语命令集
  - 兼容性数据库
  - 版本化语义
  - 自动诊断与迁移工具
key_kpi: 语料加权兼容率
hard_boundaries:
  - Stata 二进制插件 .plugin
  - 完整 Mata
  - 专有内容分发
  - 逐像素图形与逐位随机数
delivery_form: 多个 R 包 + meta 包
```

## 1. 目标定义

本项目不是复刻 Stata 产品，也不是启动或封装 Stata 进程，而是构建一个纯 R 的 **Stata 兼容运行时**：

> 让绝大多数纯 Stata 的 `.do` 文件、`.ado` 源码命令、`.dta` 数据、SMCL 帮助和常见估计后流程，在不启动 Stata、不加载 Stata 插件、不调用 Stata C API 的情况下运行。

核心判断：

1. 最大兼容的杠杆不是手写几百个命令，而是解释 Stata 语言和 ado 源码。
2. 大量 Stata 用户命令本身就是 `.ado` 源码；能解释 ado，比逐个重写命令更接近“最大限度兼容”。
3. 目标应定位为“纯 Stata 源码生态的高覆盖兼容运行时”，而不是“Stata 替代品”。
4. 兼容性必须可测量，唯一核心 KPI 是语料加权兼容率。

## 2. 核心原则

1. **不使用 Stata 内核**：不启动 Stata 进程，不调用 Stata C API，不加载 Stata 插件。
2. **源码兼容优先**：优先支持纯 Stata 源码生态，后处理 Mata 和二进制插件。
3. **ado 解释器优先**：先建 ado 解释器，再扩展命令库。
4. **语料驱动优先级**：用真实 `.do`、`.ado`、SSC 包元数据决定实现顺序。
5. **版本化语义**：每条命令和选项记录适用 Stata 版本，支持 `version` 和 `set version` 切换行为。
6. **可诊断的不支持**：不支持的功能必须给出精确原因、依赖类型和迁移建议。
7. **法律边界清晰**：不复制 Stata 代码、文档、专有数据和商业 ado；发布名避开 Stata 商标。
8. **承诺数学等价而非逐位一致**：数值结果用固定容差和测试期望验证。

## 3. 硬边界与兼容等级

### 3.1 硬边界

| 边界 | 说明 | 处理策略 |
|---|---|---|
| Stata 二进制插件 `.plugin` | 依赖 Stata 内核 ABI | 纯 R 不能加载；有独立 C 源码时可另编译为 R 扩展，否则标记不支持 |
| 完整 Mata | 类、指针、外部库、与内核深度交互 | 实现 Mata 子集；复杂 Mata 明确标记 |
| 专有内容分发 | Stata 自带数据、手册、SMCL 帮助、商业 ado | 只兼容格式和用户本地合法内容，不内置分发 |
| 逐像素图形 | Stata 图形引擎细节 | 生成等价绘图对象和绘图数据，不追求逐像素 |
| 逐位随机数 | Stata 随机数流细节 | 默认语义近似并显式标记；随机数流单独立项 |

### 3.2 兼容等级

| 等级 | 定义 |
|---|---|
| L0 | 能解析语法，不执行 |
| L1 | 数据管理与控制流语义等价 |
| L2 | 核心统计命令数值等价 |
| L3 | 纯 Stata ado 源码可解释执行 |
| L4 | 估计后、图形、SMCL 帮助、SSC 包安装流程可运行 |
| L5 | Mata 子集、文件/日志/输出命令可运行 |
| 不支持 | 二进制插件、完整 Mata、专有内容分发 |

### 3.3 核心 KPI

**语料加权兼容率**：在真实 `.do`/`.ado` 语料上，按命令和选项出现频率加权，统计：

1. 可执行率；
2. 数值等价率；
3. 选项覆盖率；
4. ado 源码可解释率；
5. 不支持原因可解释率。

不要用“支持命令个数”替代语料加权兼容率。

## 4. 系统架构

系统代号：**SCR（Stata-Compatible Runtime）**。

### 4.1 九层架构

1. **do 前端层**
   - 注释、续行、`local/global`、`tempvar/tempname`
   - 扩展宏函数、`quietly/capture`、`version`、`set`

2. **解析器层**
   - 词法、语法、AST
   - 不使用 `eval(parse())` 直接执行
   - 独立处理 Stata 表达式优先级、缺失值和宏展开时机

3. **表达式求值层**
   - Stata 数值缺失规则
   - 字符串、日期时间
   - `if/in/by`
   - `inlist/inrange/regexm` 等函数

4. **数据模型层**
   - `scr_data` 封装 `data.frame/tibble`
   - 保留变量标签、值标签、format、notes
   - 支持 Stata 扩展缺失标记、strL、日期时间、frames 子集

5. **原语命令层**
   - 数据管理、文件 I/O、`log`、`postfile`
   - `return/ereturn`、矩阵
   - `program define`、`syntax`、`args`

6. **ado 解释器层**
   - `adopath` 查找
   - `program define`、`syntax`
   - `return local/scalar/matrix`、`ereturn`
   - `capture` 错误码
   - `include/do/run`
   - 这是最大兼容的核心

7. **命令库层**
   - 核心统计用 R 后端实现
   - 大量用户命令通过 ado 解释器运行
   - 未实现原语时给出精确诊断

8. **Mata 子集层**
   - 矩阵算术、控制流、函数
   - `st_data/st_store` 子集
   - 复杂 Mata 标记不支持

9. **内容与工具层**
   - `.dta` 全版本读写
   - SMCL 帮助渲染
   - SSC 包下载与源码安装
   - 兼容性数据库
   - `scr_compat_report()`
   - 自动迁移诊断
   - 图形对象导出

### 4.2 版本化语义

每条命令和选项记录：

- 适用 Stata 版本；
- 支持等级；
- 依赖类型；
- 测试状态；
- 不支持原因。

支持 `version 17`、`set version` 切换行为。

## 5. R 包拆分建议

| R 包 | 职责 |
|---|---|
| `scrparser` | do 文件前端、宏预处理、词法、语法、AST |
| `scrdta` | `.dta` 读写、值标签、变量标签、format、notes |
| `scrruntime` | 表达式求值、命令调度、错误码、日志、版本化语义 |
| `scrcmds` | 核心数据管理和统计命令 |
| `scrado` | ado 解释器、`program define`、`syntax`、`adopath` |
| `scrmata` | Mata 子集 |
| `scrgraph` | 图形对象和绘图数据导出 |
| `scrcompat` | 兼容性数据库、兼容报告、迁移诊断 |
| `scrtest` | 语料回归、数值基准、模糊测试 |
| `scr` | meta 包，暴露用户入口 |

用户入口示例：

```r
scr_do("analysis.do")
scr_repl()
scr_install_ado("package")
scr_compat_report("analysis.do")
```

## 6. 研究步骤

1. **语料库研究**
   - 收集有许可的公开 `.do`、`.ado`、SSC 包元数据。
   - 统计命令、选项、宏、`program define`、Mata、插件依赖频率。
   - 用数据决定优先级。

2. **语言规范研究**
   - 独立整理 Stata 命令语法、宏展开时机、作用域、表达式优先级、缺失值、字符串、日期、错误码、`if/in/by`、`quietly/capture` 规则。
   - 形成自己的规范文档和测试，不复制手册。

3. **ado 生态研究**
   - 研究 `program define`、`syntax`、`args`、`return/ereturn`、`adopath`、`which`、`findfile`、`ssc install`、`.pkg` 结构、SMCL 帮助格式。
   - 确定哪些 ado 可解释，哪些依赖 Mata/插件。

4. **数据格式研究**
   - 研究 `.dta` 各版本、值标签、变量标签、format、notes、strL、编码、扩展缺失、frames。
   - 确定自研解析器与 `haven` 的边界。

5. **数值语义研究**
   - 研究 OLS/GLM/面板/稳健聚类标准误、收敛、缺失传播、随机数。
   - 承诺数学等价和固定容差，不承诺逐位一致。
   - 随机数流单独立项。

6. **图形与内容研究**
   - 研究 `graph` 语法子集、SMCL 渲染子集、`putexcel/postfile/log` 输出。
   - 专有内容不分发。

7. **法律合规研究**
   - 研究 ado 和 SSC 包许可、商标、不得复制 Stata 代码/文档/数据。
   - 发布名避开 Stata 商标，声明非官方兼容实现。

8. **可用性研究**
   - 研究错误信息、兼容报告、迁移建议、调试体验。
   - 用户最需要的是“为什么这条 ado 跑不了”。

## 7. 工作步骤

### 阶段 0：立项与边界

产出：

- 项目章程；
- 兼容等级；
- 支持/不支持清单；
- KPI；
- 许可证策略。

原则：不调用 Stata 内核，不复制专有内容。

### 阶段 1：最小垂直切片

跑通：

```text
.do 解析 → 宏展开 → use 本地 .dta → generate/replace → summarize → regress → predict → scr_result
```

先验证架构，不追求全命令库。

### 阶段 2：解析器与运行时

实现：

- 宏预处理器；
- AST；
- 表达式求值；
- `if/in/by`；
- `quietly/capture`；
- 错误码；
- `version/set`；
- 日志。

纯 R 起步，热点用 Rcpp。

### 阶段 3：数据模型与 I/O

实现：

- `scr_data`；
- `.dta` 读写；
- 与 R `data.frame` 双向转换；
- 值标签、format、notes、扩展缺失；
- `merge/append/reshape` 的 Stata 语义。

### 阶段 4：原语命令集

优先实现：

```text
use/save/describe/list/summarize/count
generate/replace/drop/keep/rename/recode
merge/append/reshape/egen/sort/bysort
if/foreach/forvalues/while
log/file/postfile
program define/syntax/args/return/ereturn
```

### 阶段 5：估计框架与核心统计

统一 `scr_est`：

- `e(b)`、`e(V)`、`e(sample)`；
- `r()`；
- `estimates store/restore`；
- `predict`；
- `test/lincom` 子集。

实现高频命令：

```text
regress/logit/ttest/tabulate
```

`margins/outreg2/estout` 后期通过 ado 解释器运行。

### 阶段 6：ado 解释器与包管理

实现：

- `adopath`；
- 命令查找；
- `program define`；
- `syntax`；
- `return/ereturn`；
- `capture`；
- `include/do/run`；
- `ssc install` 下载源码包到兼容 adopath；
- 静态扫描 `mata:`、`plugin load`、`java` 等依赖并给出兼容报告。

这是最大兼容的关键阶段。

### 阶段 7：内容兼容

实现：

- SMCL 帮助解析为文本/HTML 子集；
- `.pkg` 安装；
- 本地 `sysuse` 通过用户配置合法路径读取，不内置专有数据；
- `webuse` 只处理公开许可数据；
- `help/search/which` 做本地索引。

### 阶段 8：Mata 子集

实现：

- 矩阵算术；
- 控制流；
- 函数；
- `st_data/st_store` 子集。

复杂 Mata 明确标记。不要一开始追求完整 Mata。

### 阶段 9：图形与输出

实现：

- `twoway` 等生成 ggplot 对象和绘图数据；
- `graph export` 导出 png/pdf/svg；
- 不追求逐像素；
- 支持 `putexcel` 的 R 导出替代或 ado 可解释子集。

### 阶段 10：兼容性数据库与迁移工具

每条命令/选项记录：

- 兼容等级；
- 版本；
- 测试状态；
- 不支持原因。

`scr_compat_report("analysis.do")` 输出：

- 静态诊断；
- 缺失原语；
- Mata/插件依赖；
- 迁移建议。

### 阶段 11：测试、性能与发布

测试类型：

- 解析器单测；
- 命令语义测试；
- 数据往返；
- 数值基准；
- 语料回归；
- 模糊测试；
- 性能基准。

CI 不依赖 Stata。发布多个 R 包和 meta 包。文档明确非官方、支持矩阵和不支持清单。

### 阶段 12：治理与扩展

- 命令包插件化；
- 社区贡献必须附规范、测试、兼容等级；
- 每季度用语料库重算兼容率；
- 优先补“高频 ado 依赖的原语”，而不是盲目加命令。

## 8. 验收指标

1. 语料加权命令覆盖率；
2. 选项覆盖率；
3. 纯 Stata `.do` 文件执行成功率；
4. 纯 Stata ado 包可解释率；
5. 依赖 Mata/插件的比例；
6. 数值等价率与容差；
7. 估计后对象兼容率；
8. `.dta` 往返一致率；
9. SMCL 帮助可渲染率；
10. 性能阈值：常见数据管理命令不超过 Stata 的合理倍数，热点用 C++；
11. 兼容报告准确率：不支持原因必须可解释。

## 9. 风险与控制

| 风险 | 控制措施 |
|---|---|
| 范围爆炸 | 语料驱动优先级、命令插件化、兼容矩阵公开、先垂直切片再横向扩展 |
| 宏和表达式语义复杂 | 独立实现求值器，不简单转成 R 代码 |
| 数值逐位一致不可承诺 | 承诺数学等价 + 固定测试期望 + 容差 |
| ado 生态依赖复杂 | 静态扫描 Mata/插件/Java 依赖，给出兼容报告 |
| 法律风险 | 不复制 Stata 代码和文档，不使用 Stata 商标宣传 |
| 专有内容分发 | 只兼容格式，不内置专有数据、手册和商业 ado |
| 二进制插件不可加载 | 明确标记不支持；有独立 C 源码时另编译为 R 扩展 |
| 完整 Mata 不现实 | 实现 Mata 子集，复杂 Mata 标记不支持 |

## 10. 务实结论

最大限度兼容的正确路线是：

1. **先 ado 解释器，后命令库；**
2. **先纯 Stata 源码生态，后 Mata/插件；**
3. **先语料加权覆盖，后全量宣称。**

二进制插件、完整 Mata 和专有内容分发是硬边界；除此之外，纯 R 兼容运行时可以覆盖 Stata 生态中相当大比例的 `.do`、`.ado` 和 `.dta` 工作流。

项目应定位为“**纯 Stata 源码生态的高覆盖兼容运行时**”，而不是“Stata 替代品”。这样目标可控、指标可测、法律边界清晰。
