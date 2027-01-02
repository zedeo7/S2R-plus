---
title: 阶段 4 控制流与本地程序子集
doc_id: s2r-control-flow
version: 0.1.0
status: draft
language: zh-CN
---

# 阶段 4 控制流与本地程序子集

运行时在执行前从源语句组装块结构，执行时再逐句展开宏并求值。每个程序体命令保留原始位置。未选中的分支不求值，也不展开其语句中的宏。本地程序定义留在会话中，每次调用使用自己的局部宏和版本作用域。

| 入口 | 首轮范围 |
| --- | --- |
| `if`、`else if`、`else` | 花括号分行结构。条件取第一条观测上的值或标量，和逐行 `if` 限定词分别处理 |
| `while` | 每轮重新展开并求值条件。循环体执行结束后再判断下一轮 |
| `forvalues` | `first/last`、`first(step)last`、`first second to last` 和冒号形式。边界在进入时确定，支持负步长和空范围 |
| `foreach` | `in` 普通或带引号的值，`of local/global`，`of varlist/newlist` 的精确名称，`of numlist` 的数值及受限范围 |
| `program define` | 本地程序，支持普通类别、`rclass`、`eclass`，单独一行 `end` 结束。`program drop` 和 `program list` 管理注册表 |
| `args` 和 `syntax` | 位置参数，或限定的 `varlist/varname/anything`、`[if] [in]` 和有类型的参数。选项使用完整名称 |
| `return` 和 `ereturn` | 标量、宏、列出和清除。`rclass` 在成功结束时发布已组装的结果。`ereturn post` 的空参数形式初始化 `e()`，也可为活动估计添加自定义标量和宏 |

`quietly` 作用于整个块或程序调用。`capture` 捕获允许处理的子命令错误时，停止当前块或程序并保留出错命令的源码诊断。循环和程序不对先前已成功执行的命令做隐式回滚。资源上限和脚本结构错误会停止执行。每次执行最多 100000 个调度步骤，单个数值循环或 while 块最多 10000 次，块深度最多 64，程序调用深度最多 32。

单行控制语句、自动加载 ado、变量名缩写和范围展开、`continue`、矩阵式 `ereturn post`、高级 `syntax` 的权重/因子变量及扩展程序类别待后续验证。上述范围在 R 中解释，不调用 Stata 运行时。

[控制流回归](../../packages/s2rruntime/tests/control-flow.R) · [Stata if 参考](https://www.stata.com/manuals/pif.pdf) · [foreach 参考](https://www.stata.com/manuals/pforeach.pdf) · [forvalues 参考](https://www.stata.com/manuals/pforvalues.pdf) · [syntax 参考](https://www.stata.com/manuals/psyntax.pdf) · [return 参考](https://www.stata.com/manuals/preturn.pdf)
