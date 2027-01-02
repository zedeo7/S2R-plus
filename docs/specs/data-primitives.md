---
title: 数据检查、重命名、重编码、派生变量与保存
doc_id: s2r-data-primitives
version: 0.1.0
status: draft
language: zh-CN
---

# 数据原语命令规格

本页声明阶段 4 的基础语法和结构化输出。采用 Stata 19 的命令参考作为语义目标，释放支持声明以独立合成测试为准。读写和表达式复用既有运行时与数据层。[技术路线图](../roadmap.md) · [DTA 往返规格](m1-runtime.md)

| 命令 | 验证范围 |
| --- | --- |
| `describe [varlist] [using filename] [, short varlist]` | 查看当前数据或本地 DTA 文件的行列数、来源标签、已变更状态及选定变量的存储类型、显示格式和标签。`short` 省略变量表，`varlist` 保存全部列名到 `r(varlist)`。文件描述保留当前数据。输出为结构化记录，宽度与排序状态另待验证 |
| `list [varlist] [if] [in] [, noobs]` | 按指定变量与观测顺序输出数据表，保留数据类型。默认保留观测行号，`noobs` 使用连续显示行号。缺少变量列表时列出所有列 |
| `rename old new`、`rename (old1 old2) (new1 new2)` | 一次校验后同时改名，允许交换名称。保留列序、行序、列属性和估计样本。现有估计量及协方差的原始系数名保持一致，后续预测使用实际列名映射 |
| `recode varlist (规则) ... [if] [in] [, generate(varlist) copyrest]` | 对数值变量应用有限数值、有限闭区间、选定样本 `min/max`、普通和扩展缺失及 `missing/nonmissing/else` 规则。按顺序应用首条匹配，比较原值。默认原地更新，生成列的未选中行默认设为普通缺失，`copyrest` 保留其原值 |
| `egen [float\|double] newvar = function(argument) [if] [in] [, by(varlist) missing]` | 汇总 `mean/total/min/max/count/median/sd`、行级 `rowmean/rowtotal/rowmin/rowmax/rownonmiss/rowmiss`、分组标识 `group`。汇总可按 `by()` 或 `by/bysort` 前缀执行。`missing` 适用于 `total/rowtotal/group`。没有选中的行设为普通缺失 |
| `save filename [, replace]` | 仅写到调用方显式授权的本地输出目录。可使用带空格的双引号文件名，省略扩展名时使用 `.dta`。输出为 DTA 14，文件存在时需要 `replace`。写入成功才清除数据已变更标记，当前数据和估计状态保留 |

`describe` 的存储和格式字段优先使用 DTA 后端提供的类型与格式元数据。来源未提供存储类型时，显示当前工作区记载的类型。`list` 和 `describe` 通过 S2R+ 结果的命令日志提供结构化输出，`quietly` 和 `capture` 沿用相同调度规则。[Stata describe](https://www.stata.com/manuals/ddescribe.pdf) · [Stata list](https://www.stata.com/manuals/dlist.pdf)

`recode` 原地变换保留现有标签与格式。生成新列时使用新变量标签，原列值标签不自动继承。`egen` 的组汇总忽略缺失，并将有效组统计量写入组内所有选定行。`total` 和 `rowtotal` 对全部缺失默认生成零，带 `missing` 时返回普通缺失。`group(...), missing` 允许以普通及扩展缺失参与分组，并保持数值升序、字符串顺序与稳定的编码。生成列采用会话默认数值类型，支持显式 `float` 和 `double`。[Stata recode](https://www.stata.com/manuals/drecode.pdf) · [Stata egen](https://www.stata.com/manuals/degen.pdf) · [Stata rename group](https://www.stata.com/manuals/drenamegroup.pdf)

通配符变量列表、显示布局选项、`recode` 规则中定制值标签、额外 `egen` 函数和 `saveold` 等留待后续兼容工作。输出访问的上限由运行调用的授权目录决定，目录外的名称或未经授权的写入会产生文件权限诊断。本地 DTA 写入使用完备文件发布机制。[Stata save](https://www.stata.com/manuals/dsave.pdf)

测试覆盖元数据、选行顺序、变量交换与后续预测、重叠重编码规则与扩展缺失、分组后返回值、写入授权、覆盖保护，以及失败后的原数据和修改标记。[自动化测试](../../packages/s2rcmds/tests/testthat/test-data-primitives.R)
