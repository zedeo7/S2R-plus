---
title: reshape 长宽转换原型规格
doc_id: s2r-reshape
version: 0.1.0
status: draft
language: zh-CN
---

# reshape 长宽转换原型规格

## 支持范围

```stata
reshape long income code, i(district person) j(period)
reshape wide income code, i(district person) j(period)
```

`i()` 接受一个或多个键名，`j()` 接受一个名称，`stub` 使用普通变量名。长转宽时 `j()` 指向现有数值列。宽转长时，运行时从宽列名称末尾推断周期并创建 `j()` 列。支持 0 到 2147483647 的整数周期。后缀使用十进制标准写法，例如 `income0` 和 `income2020`。

字符串周期、前导零、显式周期列表、`@` 占位符、保存或复用 reshape 定义及 `reshape error` 留待后续实现。此规格记录当前测试的原型行为，跨版本兼容等级待验证。[Stata reshape 命令参考](https://www.stata.com/manuals/dreshape.pdf)

## 转换与验证

- 宽转长要求 `i()` 唯一。运行时为每组键生成所有推断出的周期，按 `i()`、`j()` 升序排列。列顺序为键、周期、stub 和未变换列。
- 长转宽要求 `i()` 和 `j()` 组合唯一，未列入 stub 的其他列须在同一组内保持一致。不同标记的缺失值属于不同取值。输出先列键，再按周期与 stub 顺序展开测量值，最后列出未变换列。
- 缺少的周期列或观测补普通数值缺失或空字符串。现有扩展缺失值随数据移动。支持兼容的数值、字符串、日期和时间列，同一 stub 混用不同类型会报告错误。
- 保留数据集和未变换列上的元数据。宽转长保留一组来源列共同的元数据，冲突的变换列属性会在可见日志中报告并省略。长转宽将来源 stub 的属性带到对应的输出列。变换列的 R 元素名称不作为兼容承诺，Stata 的具体存储类型和标签重写细节有待进一步对照。[Stata 标签说明](https://www.stata.com/support/faqs/data-management/apply-labels-after-reshape/)
- 键缺失、键重复、未变换变量组内变化、名称冲突、异常周期或类型不兼容会返回结构化诊断。校验通过后才替换数据，成功转换会清除原估计结果，避免继续使用旧行对应的估计样本。

## 验收向量

使用合成数据验证无序复合键、缺少的周期、数值扩展缺失、字符串空值和元数据。再将长表显式转回宽表并检查列顺序、日期常量及数值。失败向量确认 `capture` 保留诊断与原数据。[reshape 测试](../../packages/s2rcmds/tests/testthat/test-reshape.R)
