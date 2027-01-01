# 变更记录

本文件记录所有值得注意的项目变更。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)；1.0 之前接口和语义仍可能调整。

## [Unreleased]

### Added

- 后续开发步骤文档（阶段 13–20 / M5–M8）：版本差分与迁移、可复现运行包、权限化执行、估计与出版输出、受管 SSC 供应链、规模与性能、迁移工作台与生态认证。
- 与阶段 13–20 对应的 GitHub 里程碑和阶段 epic issue。

### Changed

- 开发校验依赖 PyYAML 从 6.0.2 升级到 6.0.5（[PR #1](https://github.com/zedeo7/S2R-plus/pull/1)），纳入上游合并键回归修复与 base60 整数解析限制。

### Planned

- 阶段 1：最小垂直切片（`.do` 解析 → 宏展开 → 本地 `.dta` → 数据管理 → `summarize` → `regress` → `predict`）。
- 阶段 2：解析器与运行时契约的正式实现。
- 建立可公开验证的语料清单、基线报告与首个 R 包。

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
