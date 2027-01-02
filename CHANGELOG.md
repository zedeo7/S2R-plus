# 变更记录

本文件记录所有值得注意的项目变更。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)；1.0 之前接口和语义仍可能调整。

## [Unreleased]

### Added

- 阶段 2 语言契约包含扩展宏、字符串与日期表达式，以及版本 4 和当前版本的幂优先级差异。
- 阶段 3 增加 DTA 8–15 合成往返测试和内存数据帧。
- 阶段 4 增加数据原语、控制流、本地程序与授权文件输出。阶段 5 增加 Logit、t 检验、列联表、命名估计和 Wald 推断。[阶段验收范围](docs/specs/m1-m2-runtime.md)

### Planned

- 复核真实脚本语料许可，冻结频率基线，并补充有许可的历史 DTA 文件验证。
- 工作台项目保存、可用性验收与安装器。

## [0.1.1] - 2027-01-02

### Added

- 五个 R 包（含 `s2r` meta 包）统一发布为 0.1.1，并在 [v0.1.1 发布页](https://github.com/zedeo7/S2R-plus/releases/tag/v0.1.1) 提供五个源码包归档与校验值。
- 可打钩的[推进进度与流程](docs/progress.md)，以及 README 末尾同步的中英文流程图和阶段清单，展示 M0–M12、产品线与当前版本状态。
- 数据整理命令 `count`、`sort`、`keep` 和 `drop` 的首批子集，包含 `if/in` 选行、稳定排序、列选择、元数据与估计样本对齐，以及明确的原因码。[规格](docs/specs/data-shaping.md)
- 工作台两组均值比较：双侧 Welch t 检验、分组统计、箱线图、均值差与 95% 置信区间，以及双语 HTML 报告；工作台直接调用 R `stats::t.test()`，不改变运行时 `ttest` 命令范围。[工作台规格](docs/specs/beginner-workbench.md)
- `summarize` 的可选原生数值摘要内核：x86-64 下的 C + SSE2 汇编平方偏差循环、其他平台的 C 循环和纯 R 回退，并提供可复现基准。[ADR-0006](docs/decisions/0006-native-summary-kernel.md) · [基准结果](docs/benchmarks/summary-kernel.md)
- 本地双语入门工作台，提供 CSV/DTA 导入、清洗预览与撤销、描述统计和 OLS，以及 HTML 报告与清洗数据下载。[工作台规格](docs/specs/beginner-workbench.md)
- 零基础数据分析系统的产品路线图与 ADR-0003，定义 R 计算内核、双语零代码工作台、完整工作流替代和产品验收门槛。[产品路线图](docs/product-roadmap.md)
- 阶段 3 数据管理子集，包含本地 DTA 的 `append`、按键 `merge` 和长宽格式 `reshape`。[规格和测试范围](docs/roadmap.md#阶段-3数据模型与-io)
- 阶段 1 源码原型，包括五个 R 包、本地 DTA、宏展开、生成与替换、摘要、OLS、预测和结构化诊断。
- 本地 DTA 写入接口，覆盖标签、显示格式、扩展缺失值和支持版本的 notes 往返，默认拒绝覆盖现有文件。
- R 包验证工作流，在 Linux 和 Windows 上构建、检查并运行合成端到端测试。
- 后续开发步骤文档（阶段 13–20 / M5–M8）：版本差分与迁移、可复现运行包、权限化执行、估计与出版输出、受管 SSC 供应链、规模与性能、迁移工作台与生态认证。
- 与阶段 13–20 对应的 GitHub 里程碑和阶段 epic issue。

### Changed

- 所有包版本从 `0.1.0.9000` 提升到 `0.1.1`，内部依赖最低版本同步更新；`tools/check_project.py` 增加包版本、内部依赖与 `CHANGELOG.md` 的一致性检查。
- 无权重 `summarize` 改用共享的数值摘要入口；在可用平台上使用原生内核，结果与纯 R 参考实现按数值容差核对。
- 开发校验依赖 PyYAML 从 6.0.2 升级到 6.0.5（[PR #1](https://github.com/zedeo7/S2R-plus/pull/1)），纳入上游合并键回归修复与 base60 整数解析限制。
- README 增加版本徽章、v0.1.1 源码包安装说明与中英文进度流程图；`s2rcmds` 包描述和基准记录的版本说明同步更新。

## [0.1.0] - 2026-01-01

### Added

- S2R+ 项目章程、原始研究与实施基线、架构契约、兼容性规范、端到端工作流和路线图。
- ADR-0001（项目与包命名）和 ADR-0002（语料加权兼容率工作定义）。
- Apache-2.0 许可证、商标声明、安全策略、贡献指南和行为准则。
- GitHub Actions 仓库检查、Dependabot、issue 表单与 PR 模板。
- M0–M4 里程碑与阶段 0–12 的 13 个阶段 epic issue。
- 语料与 R 包目录的使用约定。

### Notes

- 本版本仅建立项目与工作流基础，**不包含可运行的 Stata 兼容运行时**。
- 兼容性指标尚无实测基线，数值目标将在首个冻结语料快照后确定。
