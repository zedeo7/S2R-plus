# 贡献指南

感谢你愿意改进 S2R+。本项目既需要 R 代码，也需要语言规范研究、语料元数据、兼容性分析、测试基准和文档。开始之前，请先阅读 [项目章程](docs/charter.md)、[工作流](docs/workflow.md) 和 [行为准则](CODE_OF_CONDUCT.md)。

## 可以贡献什么

- **研究与语料**：有明确许可证的公开 `.do`、`.ado`、SSC 包元数据；记录来源、版本、许可证与使用限制，不提交无权再分发的原文。
- **语言与格式规范**：宏展开时机、表达式优先级、缺失值、日期、错误码、`.dta` 各版本行为、SMCL 语法子集等。
- **兼容性记录**：命令、选项、适用版本、兼容等级、依赖类型、测试状态和不支持原因。
- **测试与回归**：语义测试、数值基准、数据往返、语料回归、模糊测试与性能基准。
- **实现**：解析器、运行时、数据模型、命令库、ado 解释器、Mata 子集、图形与兼容报告。
- **文档与可用性**：迁移说明、错误诊断、贡献者文档和中文/英文文档改进。

## 研究与语料贡献

1. 先确认材料许可证允许用于本项目；无法确认时，只提交来源与观察结论，不提交原文或数据。
2. 在语料清单中记录 `corpus_id`、来源 URL、版本或 commit、获取日期、许可证、文件清单和权重。
3. 只提交统计结果与最小、可再分发的复现片段；不要提交 Stata 手册、商业 ado、Stata 自带数据或帮助文件。
4. 把“语料观察”与“规范结论”分开描述，并写明证据与不确定性。

具体格式见 [语料规范](corpus/README.md)。

## 规格贡献

任何新命令、选项或语义变更，在实现前需要一个可评审的规格，至少说明：

- 目标 Stata 版本及版本差异；
- 语法、宏展开时机、作用域与错误行为；
- 目标兼容等级（L0–L5）和不支持边界；
- 可独立验证的测试向量与数值容差；
- 依赖类型（原生 Stata、ado 源码、Mata、插件、Java 或外部程序）。

兼容等级和证据要求见 [兼容性规范](docs/compatibility.md)。

## 实现贡献

- 先开 issue 对齐范围和验收条件，再提交聚焦的 Pull Request。
- 遵守 [架构契约](docs/architecture.md) 的包边界；不要用 `eval(parse())` 直接执行 Stata 源码。
- 对不支持的情况返回结构化诊断：失败阶段、原因、依赖类型、源码位置和迁移建议。
- 测试不得依赖 Stata 可执行文件、Stata C API 或 Stata 插件；CI 中不调用 Stata。
- 新增或修改行为时同步更新规格、测试、兼容性记录和文档。
- 不要在未说明的情况下承诺与 Stata 逐位一致；数值比较使用规格中声明的容差。

## 分支与提交

- 从 `main` 创建短生命周期分支，例如 `feat/parser-macro-expansion`、`docs/compat-metrics`、`research/ssc-package-format`。
- 提交信息采用 `<type>(<scope>): <summary>`，例如：

  ```text
  spec(parser): define macro expansion order for local macros
  test(runtime): add missing-value regression vectors
  docs(compat): clarify weighted option coverage
  ```

  常用 type：`feat`、`fix`、`spec`、`test`、`research`、`docs`、`refactor`、`perf`、`build`、`ci`、`chore`。
- 一个提交只表达一个逻辑变更；不要混入无关格式化。

## Pull Request 流程

1. 使用 PR 模板，关联 issue，并填写兼容性影响与验证证据。
2. 确保仓库检查通过：

   ```sh
   python -m pip install -r requirements-dev.txt
   python tools/check_project.py
   ```

   后续加入 R 包后，还须通过对应包的测试与 `R CMD check`。
3. 至少一名维护者评审；涉及兼容语义的变更需要说明版本差异与证据。
4. 架构、命名、指标或公共 API 的重大变更须先新增或修改 ADR。
5. 默认使用 squash merge；合并后删除分支。

## 完成定义

提交被视为完成，至少需要：实现与规格一致；新增测试且现有测试通过；兼容性数据库和文档已更新；不支持边界有可理解诊断；许可证与来源已核对。不同贡献类型的完整清单见 [工作流](docs/workflow.md)。

## AI 辅助贡献

允许使用 AI 辅助工具，但提交者对所提交内容负全部责任。请：

- 核验所有生成内容的正确性、许可证兼容性和来源；
- 不把无权公开的代码、数据、手册或商业 ado 粘贴给外部模型；
- 在 PR 中说明影响实质内容的 AI 辅助情况；
- 不把“由模型生成”作为跳过测试、规范或评审的理由。

## 许可

除非另有明确说明，你提交到本仓库的贡献按 [Apache License 2.0](LICENSE) 授权。提交即表示你确认有权作此授权，且贡献不包含违反第三方许可或保密义务的内容。

## 沟通与安全

- 一般设计问题使用 GitHub issue；兼容性缺口请使用对应表单。
- 行为准则问题按 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) 私下报告。
- 安全漏洞不要公开提交，按 [SECURITY.md](SECURITY.md) 私下报告。
