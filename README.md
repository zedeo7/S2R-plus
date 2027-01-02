# S2R+

<img src="docs/assets/s2r-icon.png" alt="S2R+ 图标：代码尖括号环绕统计柱形" width="112" height="112">

**用 R 承接 Stata 分析流程，为零基础用户打造数据分析工作台**

简体中文 · [English](README.en.md)

[![GitHub Actions](https://github.com/zedeo7/S2R-plus/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/zedeo7/S2R-plus/actions/workflows/ci.yml)
[![Version 0.1.1](https://img.shields.io/badge/version-0.1.1-blue.svg)](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1)
[![Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

S2R+ 是一个独立的 Stata 源码兼容运行时。它解析本地 `.do` 文件，按语句展开宏，并在 R 中执行受支持的命令。当前原型可以读取本地 `.dta` 数据、生成和替换变量、使用 `count`/`sort`/`keep`/`drop` 整理数据、计算摘要、拟合普通最小二乘回归并生成预测。运行时无需安装 Stata。

项目的长期目标是用 R 完整承接 Stata 分析工作流。双语零代码工作台初版覆盖导入、清洗、分析（含两组均值比较）、绘图与报告。项目回放和现有脚本迁移入口在后续阶段扩展。工作台与兼容运行时共用 R 计算内核，分别验证源码兼容、工作流替代和零基础任务完成。[产品路线图](docs/product-roadmap.md) · [ADR-0003](docs/decisions/0003-r-first-analysis-system.md)

阶段 21–28 规划了 SPSS 与 SAS 数据导入、`.sps`/`.sas` 源码预检和受验证的命令子集，最终接入同一工作台。[多来源开发步骤](docs/multi-source-roadmap.md)

> [!IMPORTANT]
> **Pre-alpha · M1 原型。** 兼容范围以项目测试为准。适合用合成数据和可信脚本评估迁移可行性。涉及研究或生产结果时，请对照原流程验证数值和语义。[M1 原型规格](docs/specs/m1-runtime.md)

## 从源码安装

需要 **R 4.2 或更新版本**，数据读写依赖 `haven`。先克隆仓库。

```sh
git clone https://github.com/zedeo7/S2R-plus.git
cd S2R-plus
```

在仓库根目录启动 R，然后按依赖顺序安装五个包。

```r
install.packages("haven", repos = "https://cloud.r-project.org")

packages <- c("s2rparser", "s2rdta", "s2rruntime", "s2rcmds", "s2r")
for (package in packages) {
  install.packages(file.path("packages", package), repos = NULL, type = "source")
}
```

也可以从 [v0.1.1 发布页](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1) 下载五个源码包，按上述顺序安装。

## 运行一个完整示例

### 在图形化工作台中运行

安装上述 R 包后，在 R 中运行 `install.packages(c("shiny", "readr"), repos = "https://cloud.r-project.org")`。从仓库根目录运行 `Rscript tools/run_workbench.R`，浏览器会打开本地工作台。使用 RStudio 时，也可打开 `apps/workbench/app.R` 并点击 **Run App**。

在页面上依次选择 **导入、清洗、分析、报告**。可用内置练习数据，也可导入本地 CSV 或 DTA，预览并应用清洗，再运行摘要、线性回归或两组均值比较（Welch t 检验）。报告可导出为离线 HTML，清洗后数据可下载为 CSV。[初版范围和验收数据](docs/specs/beginner-workbench.md)

### 在 R 中运行脚本

下面的 R 代码会在临时目录中生成一份合成数据和脚本。回归使用前五行，预测覆盖全部六行。

```r
demo_dir <- tempfile("s2r-demo-")
dir.create(demo_dir)
dta <- file.path(demo_dir, "observations.dta")
script <- file.path(demo_dir, "analysis.do")

haven::write_dta(data.frame(x = 1:6, y = c(6, 6, 12, 14, 17, 20)), dta,
                 version = 14L)
writeLines(c(
  "version 19",
  sprintf('use "%s", clear', normalizePath(dta, winslash = "/")),
  "generate double x2 = x * 2",
  "quietly summarize x2",
  "regress y x if x <= 5",
  "predict double fitted, xb"
), script)

result <- s2r::s2r_do(script)
stopifnot(result$ok)
result$r$mean                         # 7
result$e$b                           # x = 3, _cons = 2
as.double(as.data.frame(result$data)$fitted)  # 5 8 11 14 17 20
```

运行自己的脚本时，调用 `s2r::s2r_do("analysis.do")` 即可。脚本须为本地 UTF-8 文本。`use` 中的相对数据路径以 **R 当前工作目录**为基准。可用 `s2rdta::s2r_write_dta(result$data, "output.dta")` 从 R 导出结果，默认拒绝覆盖已有文件。

| 结果字段 | 内容 |
| --- | --- |
| `ok`、`rc` | 脚本是否成功，以及首个未被 `capture` 捕获的失败码。成功时为 `0` |
| `data` | 当前数据集，可用 `as.data.frame()` 转换 |
| `r`、`e` | 摘要结果，以及系数 `e$b`、协方差 `e$V` 和估计样本 `e$sample` 等估计结果 |
| `diagnostics`、`log` | 带源码位置的诊断，以及包含命令、宏引用和输出的执行记录 |

遇到失败时，先查看 `result$diagnostics`。`s2r_do()` 默认遇到首个未捕获的命令错误即停止。设置 `stop_on_error = FALSE` 可继续执行后续命令并收集诊断。脚本级前端错误会在执行命令前终止。[`s2r_execute()` 参考](packages/s2rruntime/man/s2r_execute.Rd)

## 数据整理、两组比较与摘要内核

### 数据整理命令

`count`、`sort`、`keep` 和 `drop` 可直接用于 `.do` 脚本。下面的示例延续上一节的合成数据：

```r
shaping_script <- file.path(demo_dir, "shaping.do")
writeLines(c(
  sprintf('use "%s", clear', normalizePath(dta, winslash = "/")),
  "sort y x",
  "keep if x >= 2",
  "count if y >= 12",
  "quietly summarize y"
), shaping_script)

shaped <- s2r::s2r_do(shaping_script)
as.data.frame(shaped$data)   # x 为 2..6，y 为 6、12、14、17、20
shaped$r$mean                # 13.8；count 的 r(N) 已被随后的 summarize 更新
```

`sort` 支持多键稳定排序；数值缺失按 `.`、`.a`…`.z` 排列，字符按 UTF-8 编码单元排序。`keep` 和 `drop` 可用 `if/in` 选行，或用变量列表选列；行选择会同步 `e(sample)`，元数据随数据集和保留列保留。完整语法、排序细节、零行结果和错误原因码见[数据整理命令规格](docs/specs/data-shaping.md)。

### 工作台两组均值比较

在分析页勾选 **比较两组均值（Welch t 检验）**，选择数值结果变量和恰好包含两组的分组变量，即可得到分组统计、均值差与 95% 置信区间、箱线图和双语 HTML 报告。工作台直接调用 R `stats::t.test(var.equal = FALSE)`；内置练习数据的 `group` 有三组，比较时请载入恰有两组的数据。详见[工作台规格](docs/specs/beginner-workbench.md)。

### 可选原生摘要内核

`summarize` 在 x86-64 GNU/Clang 下使用 C + SSE2 汇编内核；其他平台使用 C 循环，运行时在原生例程不可用时自动回退纯 R，也可通过 `options(s2r.summary.engine = "r")` 强制使用纯 R。当前 Windows x86-64 基准中，内核本身在 1 万行以上约为纯 R 的 2.2–2.4 倍；端到端 `summarize` 在 10 万至 500 万行约为 1.4–1.8 倍，小数据主要受解析和调度开销影响。这些数字来自单台机器，不构成跨平台性能承诺。详见 [ADR-0006](docs/decisions/0006-native-summary-kernel.md) 与[基准记录](docs/benchmarks/summary-kernel.md)。

## 当前支持范围

| 能力 | 已实现的原型范围 |
| --- | --- |
| 脚本 | 注释、续行、基本局部和全局宏、`if/in`、部分命令的 `by/bysort`、`quietly` 和 `capture`。`version` 与 `set version` 更新版本上下文 |
| 数据 | `use` 读取本地 `.dta`。`generate` 和 `replace` 支持部分表达式及选行条件 |
| 数据管理 | 本地文件 [`append`](docs/specs/append.md)、按键 [`merge`](docs/specs/merge.md)、数值期次的 [`reshape`](docs/specs/reshape.md)，以及 [`count`、`sort`、`keep`、`drop`](docs/specs/data-shaping.md) 子集 |
| 统计 | 无权重 `summarize`、满秩无权重 OLS `regress`、`predict, xb` 和 `predict, residuals`。`summarize` 在 x86-64 GNU/Clang 下使用可选 C + SSE2 汇编内核，其他平台使用 C 循环，并可在运行时回退纯 R |
| R 侧导出 | `s2r_write_dta()` 默认写 DTA 14。标签、显示格式、扩展缺失和时间戳的往返有测试。写入 notes 需要 `haven >= 2.6.0` |

`version` 可记录脚本语境，跨版本行为仍需单独验证。通用 `.ado` 执行、SSC 安装、Mata 子集、图形和兼容报告属于后续阶段。二进制 `.plugin`、完整 Mata 和分发 Stata 专有内容超出项目范围。现有原型适用于可信本地输入，权限隔离仍在规划中。[原型规格](docs/specs/m1-runtime.md) · [DTA 写入参考](packages/s2rdta/man/s2r_write_dta.Rd) · [安全策略](SECURITY.md)

开发分支新增扩展宏、字符串与日期表达式、版本化求值、DTA 8–15 合成往返矩阵、内存帧、控制流及授权写入。统计脚本可运行 Logit、t 检验、列联表、估计存取与 Wald 推断。各项参数和剩余验收范围见 [M1/M2 规格](docs/specs/m1-m2-runtime.md)。

## 架构与路线图

| 包 | 职责 |
| --- | --- |
| `s2rparser` | 将脚本转换为带源码位置的语法结构，记录宏引用 |
| `s2rdta` | 封装 `s2r_data`，读写本地 `.dta` |
| `s2rruntime` | 表达式求值、会话、命令调度、诊断和日志 |
| `s2rcmds` | 注册数据操作和统计命令 |
| `s2r` | 装配默认命令并提供 `s2r_do()` 入口 |

主线从最小可验证流程扩展到数据管理、估计框架和 ado 解释。项目使用语料加权兼容率（WCR）和边界外占比衡量覆盖情况。冻结语料基线仍待建立，目前没有可报告的兼容率。[架构契约](docs/architecture.md) · [路线图](docs/roadmap.md) · [后续阶段](docs/future-development.md) · [兼容性规范](docs/compatibility.md) · [命名 ADR-0001](docs/decisions/0001-naming.md) · [指标 ADR-0002](docs/decisions/0002-compatibility-metric.md)

## 测试与贡献

在 R 中安装测试依赖，然后从仓库根目录运行检查。

```r
install.packages(c("haven", "testthat"), repos = "https://cloud.r-project.org")
```

```sh
Rscript tools/check_r_packages.R
```

检查脚本按依赖顺序构建、测试并安装各包。GitHub Actions 在 Linux 和 Windows 上运行这套检查。报告兼容性缺口时，请附最小脚本、合成数据或可再分发的夹具、目标 Stata 版本和预期结果。[贡献指南](CONTRIBUTING.md) · [问题追踪](https://github.com/zedeo7/S2R-plus/issues) · [语料规范](corpus/README.md) · [变更记录](CHANGELOG.md)

## 许可证

代码与文档采用 [Apache License 2.0](LICENSE)。S2R+ 是独立的非官方项目。“Stata”是 StataCorp LLC 的商标。商标和项目关系声明见 [NOTICE](NOTICE)。

## 推进进度

> 最后更新：2027-01-02 · 当前版本：[v0.1.1](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1)。✅ 已完成 · 🟡 进行中 · ⬜ 尚未开始。完整清单、状态依据与维护方式见[推进进度与流程](docs/progress.md)。

```mermaid
flowchart TD
    subgraph TECH["技术主线"]
        M0["✅ M0 · 基础与边界<br/>阶段 0 · v0.1.0"] --> M1["🟡 M1 · 端到端原型<br/>阶段 1 已发布 · 阶段 2 待合入"]
        M1 --> M2["🟡 M2 · 数据、原语与估计<br/>主要子集已实现 · 外部证据待补"]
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

**阶段清单**

- [x] M0 基础与边界（v0.1.0）
- [x] 阶段 1 最小垂直切片：R 源码运行时原型
- [x] 阶段 3 数据管理首批子集：`append`/`merge`/`reshape` 与 `count`/`sort`/`keep`/`drop`
- [x] 入门工作台原型与原生摘要内核（v0.1.1）
- [ ] 阶段 2 解析器与运行时固化（进行中）
- [ ] 阶段 4 原语命令集与阶段 5 估计框架（进行中）
- [ ] 工作台产品化：项目保存、安装器、可用性验收
- [ ] M3、M4 与后续阶段 6–20
- [ ] 多来源扩展阶段 21–28（SPSS / SAS）
