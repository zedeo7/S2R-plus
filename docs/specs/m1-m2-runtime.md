---
title: M1 语言契约与 M2 阶段验收
doc_id: s2r-m1-m2-runtime
version: 0.1.0
status: draft
language: zh-CN
---

# M1 语言契约与 M2 阶段验收

## M1 解析与执行

- 扩展宏包含 `word count`、`word # of`、`copy local/global`、`strlen` 与 `ustrlen`。覆盖声明式 local/global 和内联宏展开。超出这组运算的扩展宏返回诊断。
- 表达式支持常用文本长度、ASCII 大小写、子串、数值转换、日期构造和提取。日期字符串子集接受 `YMD`、`MDY`、`DMY` 掩码与四位年份。日值和毫秒值以 1960-01-01 为原点。
- `version` 的实测语义差异为幂和一元负号的优先级。`-2^2` 默认是 `-4`，版本 4 下为 `4`。行前缀版本限定当前语句，已声明的会话版本用于后续语句。[Stata 版本行为示例](https://www.stata.com/support/faqs/programming/macros-with-power-operator/)
- 定位信息保留文件、行列和宏展开轨迹。测试直接运行 R 包；M1 端到端入口及后续固化清单见 [原型规格](m1-runtime.md)。[语言契约测试](../../packages/s2rruntime/tests/language-contract.R)

## M2 数据帧、写入和估计

- `frame create/change/copy/rename/drop/dir` 在版本 16 及以上开启。当前帧有独立的数据及未保存标志，复制目标按数据副本初始化。支持 `frame copy …, replace`。链接帧、持久化帧集和帧前缀待验证。
- `save`、`log`、`file` 和 `postfile` 由 R 调用方通过 `output_dir` 授权单一目录。日志为 UTF-8 文本，用 `log on/off` 暂停和恢复。日志在 `log close` 时发布，保留命令名、源文件位置和可见结果。`quietly` 抑制结果。SMCL 格式待实现。[文件与 postfile](file-primitives.md)
- `regress` 与 `logit` 共用 `s2r_est` 的系数、协方差与观测样本。`estimates store/restore/dir/drop/clear` 管理命名模型。`store, nocopy` 保存后清除当前估计。排序与删行同步样本；跨帧恢复保留参数，对当前帧的样本标为假。变量改名后预测使用新变量名，已拟合系数仍使用原标签。
- `test` 接受单个仿射等式或系数列表，用协方差计算 OLS 的 F 统计量和对数几率模型的卡方统计量。`lincom` 接受仿射组合和 `level()`，使用残差自由度决定 t 或正态推断。`predict` 的模型选项与数值基准见 [核心统计](core-statistics.md)。

## 验收范围

共同集成测试覆盖文件授权、样本重排、跨帧恢复和两种模型的独立数值断言。数据操作、文件与控制流各自公布语法与诊断。阶段 4 的真实脚本频率排序仍需固定来源、许可、版本与统计方法；合成样本用于回归验证。阶段 3 的历史文件外部验证也保持开放。运行 ado 所需的加载、搜索路径、依赖和解释能力在 M3 验收，随后验证 `margins`、`outreg2`、`estout`。

[集成测试](../../packages/s2rcmds/tests/testthat/test-estimate-frames-log.R) · [DTA 边界](../decisions/0007-dta-adapter-boundary.md) · [数据原语](data-primitives.md) · [控制流](control-flow.md)
