---
title: 数据整理命令规格：count、sort、keep 和 drop
doc_id: s2r-data-shaping
version: 0.1.0
status: draft
language: zh-CN
---

# 数据整理命令规格：count、sort、keep 和 drop

本规格记录 `s2rcmds` 中新增的四个数据整理命令子集。它们复用运行时的 `if/in` 选行、变量解析、数据和估计元数据规则，不扩展解析器语法，也不声明完整的 Stata 兼容等级。[M1 运行时规格](m1-runtime.md) · [兼容性规范](../compatibility.md)

实现位于 [data-shaping.R](../../packages/s2rcmds/R/data-shaping.R)，命令注册位于 [register.R](../../packages/s2rcmds/R/register.R)。

## 命令范围

| 命令 | 支持形式 | 效果 |
| --- | --- | --- |
| `count` | `count`、`count if ...`、`count in ...`、`count if ... in ...` | 统计选中的观测数并写入 `r(N)`，不修改数据 |
| `sort` | `sort varlist` | 按变量列表稳定排序观测，不修改列集合 |
| `keep` | `keep varlist` 或 `keep if/in` | 保留列或观测 |
| `drop` | `drop varlist` 或 `drop if/in` | 删除列或观测 |

未列出的选项、权重、`by` 前缀和混合语法不在本子集中；遇到不支持的输入时返回带原因码的诊断，而不是猜测语义。

## 选行与元数据规则

- `if` 和 `in` 由运行时在执行命令前按当前数据计算行号集合。行号和条件均以命令执行前的观测顺序为准。
- 行选择保留数据集属性（如 `label`、`notes`）以及每一列的属性（如 `label`、`format.stata`、值标签）。行名重置为连续行号。
- 若当前估计对象含与数据行数一致的 `e(sample)`，行选择会同步取子集；后续回归或 `predict` 继续与当前数据对齐。列选择不改变行数，也不改变 `e(sample)`。
- 行选择允许结果为零行：保留列结构和元数据，`count` 随后报告零。列选择至少保留一列。
- 成功修改数据后设置数据变更标记；`sort` 在顺序本来就有序时不修改数据。`count` 和列选择不改变估计对象。

## count

`count` 要求已经载入数据，否则返回 `no_data`。它只接受 `if` 和 `in` 选行，变量列表或其他参数返回 `unsupported_count_syntax`。命令把 `r()` 设置为 `list(N = length(rows))`，其中 `r(N)` 为数值型，并返回该计数。命令不修改数据、列或估计对象。

## sort

`sort` 只接受一个或多个互不相同的变量名，按列出顺序依次作为主键和次键。缺少变量返回 `missing_sort_variables`，未知变量返回 `variable_not_found`，重复变量返回 `duplicate_sort_variable`。`sort` 不接受 `if/in`，运行时返回 `qualifier_not_allowed`。

排序键行为：

- 数值和逻辑列按普通数值升序；有限数值之后是缺失值，缺失标签按 `.`、`.a`、…、`.z` 排列。该顺序复用运行时的扩展缺失表示，见 [M1 运行时规格](m1-runtime.md)。
- 字符列按 UTF-8 编码单元排序（radix 的 C 区域顺序，而不是本地化排序规则）；`NA` 与空字符串视为字符缺失并排在最前。
- 相同键值的观测保持原有相对顺序（稳定排序）。排序只调整行顺序，不改变列顺序。

成功的排序保留数据集和列的属性，并按新顺序同步 `e(sample)`。若数据已经按给定键有序，则不替换数据。

## keep 和 drop

行形式和列形式互斥。

- 行形式：`keep if ...`、`keep in ...`、`drop if ...` 和 `drop in ...`。`keep` 保留选中的行；`drop` 保留未选中的行。`if` 与 `in` 可以同时出现，行为由运行时行选择规则决定。结果可以为零行。
- 列形式：`keep varlist` 保留列出的列；`drop varlist` 删除列出的列。输出列顺序始终是原数据集顺序，而不是参数书写顺序。重复列名会被去重；至少保留一列，删除全部列返回 `cannot_drop_all_variables`。
- 在同一命令中混合变量列表与 `if/in` 返回 `unsupported_keep_syntax` 或 `unsupported_drop_syntax`。缺少参数返回 `missing_keep_variables` 或 `missing_drop_variables`；未知变量返回 `variable_not_found`。
- 列选择保留数据集属性和保留列的列属性；行选择按上一节同步元数据和 `e(sample)`。

## 诊断原因码

| 原因码 | 触发条件 |
| --- | --- |
| `no_data` | 未载入数据时执行 `count`（其他命令复用运行时的无数据诊断） |
| `unsupported_count_syntax` | `count` 带变量列表或其他参数 |
| `missing_sort_variables` | `sort` 没有变量 |
| `duplicate_sort_variable` | `sort` 的变量列表重复 |
| `qualifier_not_allowed` | `sort` 带 `if` 或 `in` |
| `variable_not_found` | 变量列表引用不存在的列 |
| `missing_keep_variables` / `missing_drop_variables` | `keep` 或 `drop` 没有参数 |
| `unsupported_keep_syntax` / `unsupported_drop_syntax` | 变量列表与 `if/in` 混用 |
| `cannot_drop_all_variables` | `drop varlist` 删除所有列 |

## 验收证据

自动化测试位于 [test-shaping.R](../../packages/s2rcmds/tests/testthat/test-shaping.R)，覆盖：`count` 的 `if/in` 与 `r(N)`；行选择后标签、notes、`e(sample)` 和回归结果对齐；零行结果与列结构保留；列选择的数据集与列元数据、未知变量和删除全部列；字符串、数值、扩展缺失与稳定排序；以及缺参、重复和混合语法的原因码。测试通过本地 R 4.5.3 和 GitHub Actions 的 Ubuntu/Windows 包检查运行。
