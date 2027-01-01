---
title: M1 原型运行时规格
doc_id: s2r-m1-runtime
version: 0.1.0
status: draft
language: zh-CN
---

# M1 原型运行时规格

## 设计审查

- 阶段 1 的验收流程需要在阶段 3–5 的数据、命令和估计工作之前运行。首个切片直接按目标包边界落地，解析器生成 AST，运行时调度命令，数据包管理 I/O，命令包返回摘要和估计结果。阶段 3–5 可分别替换各层的最小实现。
- 工作流将兼容承诺绑定到命令、选项、版本和证据。本规格记录原型级测试范围。阶段 2 的版本声明先进入上下文，跨版本语义由后续规格和差分向量证明。
- `use` 需要明确路径语义和数据后端。相对路径按调用时工作目录解析，脚本可放在其他目录。原型依赖 MIT 许可的 haven，通过其 ReadStat 后端读取本地 DTA，测试也用同一后端生成合成数据。元数据与格式覆盖以可验证的往返为准。[haven 的 DTA 读写接口](https://haven.tidyverse.org/reference/read_dta.html) · [CRAN 包信息](https://CRAN.R-project.org/package=haven)
- 估计和预测共享包间可检查的结果对象，避免把 R 拟合对象当作公共接口。以合成数据上的独立 OLS 推导作为首个数值验收证据。
- 阶段 6–7 的包安装与阶段 15 的不可信源码隔离是两个不同的验收目标。前者需要明确安装路径、覆盖行为和可信输入范围，后者还需要验证权限边界。当前切片从可信脚本读取本地数据，为后续权限模型保留文件与调度接口。[主线](../roadmap.md) · [后续阶段](../future-development.md)

## 调用与测试边界

| 能力 | 原型范围 | 证据 |
|---|---|---|
| `s2r_do()` | 每次调用创建新会话，运行本地 UTF-8 脚本并返回 `s2r_result` | [端到端测试](../../packages/s2r/tests/testthat/test-do.R) |
| `use` | 读取本地路径，切片使用 Stata 14 格式的合成数据与 `clear` | [合成脚本](../../packages/s2r/tests/testthat/fixtures/analysis.do) |
| `generate/replace` | 数值表达式、变量赋值及 `if/in` 选行，包括 `generate double` | [合成脚本](../../packages/s2r/tests/testthat/fixtures/analysis.do) |
| `summarize` | 基本无权重数值摘要，通过 `r()` 读取 | [端到端测试](../../packages/s2r/tests/testthat/test-do.R) |
| `regress/predict` | 满秩、有截距的普通最小二乘与 `predict, xb`，预测可覆盖估计样本之外的数据 | [端到端测试](../../packages/s2r/tests/testthat/test-do.R) |
| 失败与恢复 | 失败结果保留源码位置。`capture` 允许继续运行，调用者可控制普通错误后是否继续 | [端到端测试](../../packages/s2r/tests/testthat/test-do.R) |

解析器支持行续接、分隔符、注释和基本宏引用，并保留源位置。运行时逐条展开并调度，因而后续命令可以使用本次脚本前面赋值的宏。`if/in` 使用统一的选行语义，支持的命令由同一调度层处理 `by/bysort`。日志是返回结果中的结构化事件，包含宏引用、源码位置和错误码。扩展宏函数、通用 ado 执行和跨版本差异基准仍待完成。[解析器测试](../../packages/s2rparser/tests/testthat/test-parser.R) · [运行时测试](../../packages/s2rruntime/tests/runtime.R)

测试执行 `version 19`，并检查版本上下文可更新。上表记录切片覆盖的语法与行为。整条工作流尚需更广的 Stata 语义对照，才能按 [兼容性规范](../compatibility.md) 登记目标等级或计入 WCR。

## 合成验收向量

令 `x = 1:6`，`y = 2 + 3x + (1,-2,1,0,0,0)`。前五行的残差向量与截距、`x` 两列都正交。由此得到斜率 3、截距 2、残差平方和 6、残差自由度 3，以及按 `(x, _cons)` 排列的协方差矩阵 `[[0.2,-0.6],[-0.6,2.2]]`。估计使用前五行，线性预测覆盖六行。选行后的 `z` 摘要均值为 7.25。标签、状态和估计样本精确检查。系数、协方差和预测值使用 `1e-10` 的 testthat 容差。

## 阶段 3 的首个交付

`s2r_data()` 按属性保留 R 数据帧与列元数据。`s2r_write_dta()` 接受 haven 的写入版本 8–15，默认 14。当前往返证据覆盖版本 14 的数据集标签、变量标签、值标签、显示格式、带标记的缺失值和 UTC 时间点。notes 写入需要 haven 2.6.0 或更新版本。写入先在目标目录生成完整文件，默认以独占方式发布，需要文件系统支持硬链接。显式允许替换时以同目录重命名发布。覆盖条件、失败后保留原文件以及后端元数据边界均有文档和测试。[写入接口](../../packages/s2rdta/man/s2r_write_dta.Rd) · [数据包测试](../../packages/s2rdta/tests/testthat/test-data.R)

## 进入后续阶段的固化清单

1. 阶段 2 扩充宏的嵌套与作用域、命令语法、日志和按版本的语义证据。
2. 阶段 3 确定 DTA 版本、编码、notes、长字符串、缺失表示及 frames 的覆盖与补齐方式，验证数据合并和重整时的元数据传播。
3. 阶段 4 补齐控制流和程序原语，让 ado 处理器可以复用同一调度和诊断通道。
4. 阶段 5 统一估计结果接口，扩充秩亏、权重、稳健及聚类方差、推断和估计后命令的基准。

相关语义的公开入口见 [Stata 数据管理参考](https://www.stata.com/manuals/d.pdf)、[线性回归参考](https://www.stata.com/manuals/rregress.pdf) 和 [回归估计后参考](https://www.stata.com/manuals/rregresspostestimation.pdf)。
