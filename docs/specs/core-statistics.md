---
title: M2 核心统计命令规格
doc_id: s2r-m2-core-statistics
version: 0.1.0
status: draft
language: zh-CN
---

# M2 核心统计命令规格

本轮面向 `version 19` 的无权重子集。使用独立公式、R 参考函数和可解析求解的合成数据验证。版本声明参与运行时上下文，完整 Stata 版本间差分证据留待后续验证。[兼容性规范](../compatibility.md)

三个命令接受 `if/in` 与已支持的简单 `by/bysort` 群组调用。普通与扩展缺失值的处理按各命令明确。未知选项、变量、缺少样本或无法计算的统计量返回结构化诊断。测试对恰好可解的回归向量用 `1e-9` 阈值，对频数、类别和样本掩码作精确比较。[命令测试](../../packages/s2rcmds/tests/testthat/test-core-statistics.R)

## 二元逻辑回归

```stata
logit outcome x1 x2 if eligible == 1
predict double probability, pr
predict double fitted_index, xb
predict double estimation_only if e(sample)
```

`logit` 对数值因变量与普通数值预测变量拟合无权重二项极大似然模型。零为负类，其他有限值为正类。估计会剔除模型字段缺失的行，默认含截距，可指定 `noconstant`。通过 R 的二项 IWLS 拟合，以估计点的观测信息矩阵计算协方差。秩亏、分离或未获得稳定的有限解时提供诊断。当前范围是保留完整的已选样本进行拟合，复杂的变量剔除、因子变量、权重、offset、聚类和稳健方差留待后续。[Stata logit](https://www.stata.com/manuals/rlogit.pdf)

模型输出与 `regress` 共用 `s2r_est` 结构，包含有效样本数 `N`、样本掩码 `sample`、命名系数 `b` 和协方差 `V`。报告包含对数似然、迭代次数和收敛状态。带截距且含预测变量时提供相对仅截距模型的似然比检验。`predict` 默认为正类概率，`xb` 为线性指数。可以对估计样本以外且预测字段有效的选择行预测。逻辑回归专用残差、中介推断与边际效应尚待验证。[Stata logit 估计后](https://www.stata.com/manuals/rlogisticpostestimation.pdf)

验收设计的预测变量为 0 或 1。第一组 6 行中 2 为正类，第二组 8 行中 6 为正类。独立解为截距 `−log(2)`、斜率 `log(6)`，两个预测概率分别为 `1/3` 和 `3/4`；样本外测试点的预测值为 `18/19`。协方差按两个独立二项组的方差计算。

## 均值 t 检验

```stata
ttest score == 10, level(90)
ttest before == after
ttest series_a == series_b, unpaired
ttest score, by(group) unequal
ttest score, by(group) welch reverse
```

支持单样本、配对、按两列或按数值分组的独立样本。配对按行同时排除缺失，独立样本分别剔除缺失。分组默认按较小组值减较大组值，`reverse` 仅用于数值分组并反转顺序。每组至少需两条有效记录，零标准误或无定义统计返回诊断。

独立样本默认用合并方差。`unequal` 使用 Satterthwaite 自由度，`welch` 使用 Stata 文档中单独给出的 1947 自由度公式，使用相同的非合并标准误。两种自由度不能混用。`r()` 记录组样本和均值、分布参数、估计差、置信区间以及左尾、右尾和双侧概率。`level()` 指定百分比，默认 95 或当前 `set level` 设置。[Stata ttest](https://www.stata.com/manuals/rttest.pdf) · [置信水平](https://www.stata.com/manuals/rlevel.pdf)

## 频数表与交叉表

```stata
tabulate category, missing
tabulate category group, row column cell chi2
```

支持一维和二维无权重计数，类别来自单列数值或字符串。数值按值递增，之后按扩展缺失顺序列出已观察类别，字符串按编码字节次序排列。默认排除用于表格的任何缺失字段；指定 `missing` 保留普通和不同扩展缺失类别，空字符串也是一个缺失类别。结果分别提供原始类别代码与标签，标签不用于合并类别。

一维提供频数、百分比和累计百分比，并记录 `r(N)`、`r(r)`。二维返回频数矩阵和列数 `r(c)`。`row`、`column`、`cell` 添加各自的百分比矩阵，`chi2` 提供不作连续性校正的 Pearson 卡方统计和相应概率。在只有一行或一列时拒绝请求卡方。采用 Stata/SE 文档中的类别上限。权重、生成指示变量、Fisher 检验与其他关联统计未纳入本轮。[Stata 单向频数表](https://www.stata.com/manuals/rtabulateoneway.pdf) · [Stata 双向频数表](https://www.stata.com/manuals/rtabulatetwoway.pdf)
