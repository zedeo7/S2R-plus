# 语料规范

语料是 S2R+ 决定实现优先级和计算 [语料加权兼容率](../docs/compatibility.md) 的证据基础。**许可合规优先于样本量。** 当前仓库不包含任何真实语料；这里定义未来收录和复核的规则。

## 收录原则

1. 只使用公开可访问且许可证允许本项目使用、保存元数据或再分发的材料。许可证不明、禁止衍生分析或含保密数据的材料不得进入冻结语料。
2. 默认只在仓库保存清单、命令/选项频率摘要、静态扫描结果和可再分发的最小测试片段；不保存 Stata 数据、手册、帮助文件或商业 ado，除非有明确且经过复核的许可。
3. 每个语料条目可追溯到来源、版本与许可证；不得从未经许可的镜像或聚合包中抓取。
4. 语料只描述需求与兼容性证据，不授权复制第三方代码进入 S2R+ 实现。

## 清单字段

冻结快照应提供版本化的清单，至少包含：

```yaml
corpus_id: example-2026-01
title: Example research corpus
source_url: https://example.org/project
source_version: v1.0.0
retrieved_at: 2026-01-01
license: MIT
license_review:
  reviewer: maintainer-handle
  date: 2026-01-01
  notes: 只收录 .do 统计摘要；不复制原文
raw_content_committed: false
corpus_weight: 1
files: []
weights:
  unit: invocation_occurrence
  notes: 默认每次调用权重为 1
usage: [priority_research, compatibility_report]
exclusions: []
```

实际条目可扩展字段，但不得省略来源、版本、许可证、获取日期、内容是否入库和权重口径。示例仅说明结构，不是已收录语料。

## 工作方式

1. 用 issue 提出语料候选，说明研究问题、来源、许可证与预期用途。
2. 维护者完成许可证复核后，记录清单并分配 `corpus_id`。
3. 执行静态扫描或运行测量，保存工具版本、配置和输出；原始扫描结果不得伪称为执行结果。
4. 冻结快照用于基线；更新语料须发布新 `corpus_id`，保留旧快照索引以便复现比较。
5. 第三方要求移除内容时，停止使用相关快照，记录处置并重算受影响指标。

## 禁止事项

- 不提交 Stata 自带示例数据、商业 ado、手册、SMCL 帮助文档或在许可证外获得的包。
- 不把含个人身份信息、受限人类受试者数据或未匿名化的数据作为语料或测试夹具。
- 不因“只用于测试”而绕过许可证；测试夹具同样需要来源与再分发权。
- 不在 CI 中调用 Stata 或以 Stata 生成的专有输出作为未经复核的黄金文件。

## 阶段 4 候选

| 来源 | 可用于调查的范围 | 样本偏向 |
| --- | --- | --- |
| [World Bank Stata](https://github.com/worldbank/stata) | 公开数据管理与分析命令 | 命令实现及维护脚本 |
| [World Bank Stata Visual Library](https://github.com/worldbank/stata-visual-library) | 公开绘图与结果呈现脚本 | 图形和制表 |

两个项目都声明使用 MIT 与世界银行 IGO 附款。收录前由维护者审核指定提交的许可证、附款与逐文件来源。静态扫描只读取复核过的脚本，按来源分别统计解析出的命令和选项，并单列未解析语句、非执行注释与排除文件。不将绘图库或命令实现的高频用法外推为所有迁移项目的需求。
