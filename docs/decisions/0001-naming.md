---
title: ADR-0001 项目、运行时与 R 包命名
doc_id: s2r-adr-0001
adr: 0001
version: 1.0.0
status: accepted
date: 2026-01-01
language: zh-CN
---

# ADR-0001：项目、运行时与 R 包命名

## 背景

原始研究与实施基线使用 `SCR`（Stata-Compatible Runtime）作为项目名，并使用 `scr*` 作为 R 包名和 `scr_*()` 作为公共函数名。用户将项目定名为 **S2R+**。同时，GitHub 仓库名只接受字母、数字、点、连字符和下划线，不能使用 `+`。

如果没有统一裁决，仓库标题、包名、接口和文档会在 `SCR` 与 `S2R+` 之间漂移，兼容性元数据也难以稳定引用。

## 决策

1. **对人类用户**：项目与发行版名称为 **S2R+**；中文描述为“以 R 为宿主的 Stata 源码兼容运行时”。
2. **对历史与研究语境**：`SCR` / “Stata-Compatible Runtime” 保留为运行时概念名和原始方案代号；原始方案存档不改写。
3. **GitHub 仓库**：slug 使用 `S2R-plus`，URL 为 <https://github.com/zedeo7/S2R-plus>。仓库名中的 `plus` 仅用于满足平台字符限制。
4. **R 包命名空间**：所有包使用 `s2r` 前缀，公共函数使用 `s2r_` 前缀；1.0 之前如需更改须另立 ADR。
5. **新文档与代码**：统一使用 S2R+ / `s2r*`；引用原始方案时保留原文及其历史名称。

| 原始方案 | 采用名称 | 职责 |
|---|---|---|
| `scrparser` | `s2rparser` | 前端、宏、词法、语法、AST |
| `scrdta` | `s2rdta` | 数据模型与 `.dta` I/O |
| `scrruntime` | `s2rruntime` | 求值、调度、会话与诊断 |
| `scrcmds` | `s2rcmds` | 原语与核心统计命令 |
| `scrado` | `s2rado` | ado 解释器与源码包管理 |
| `scrmata` | `s2rmata` | Mata 子集 |
| `scrgraph` | `s2rgraph` | 图形对象与导出 |
| `scrcompat` | `s2rcompat` | 兼容性数据库与报告 |
| `scrtest` | `s2rtest` | 测试与基准 |
| `scr` | `s2r` | 用户入口与 meta 包 |
| `scr_do()` | `s2r_do()` | 执行 `.do` 文件 |
| `scr_repl()` | `s2r_repl()` | 交互入口（后续设计） |
| `scr_install_ado()` | `s2r_install_ado()` | 安装 ado 源码包 |
| `scr_compat_report()` | `s2r_compat_report()` | 兼容性报告 |
| `scr_data` / `scr_result` / `scr_est` | `s2r_data` / `s2r_result` / `s2r_est` | 核心对象 |

## 后果

- 新文档、路线图 issue 和 CI 校验统一使用 S2R+ 与 `s2r*`；原始方案中的旧名称不视为错误。
- 对外链接使用 `S2R-plus`；用户界面、README 标题和发布名称使用 `S2R+`。
- 包名与函数名在 1.0 前仍可能因评审调整，但不得在不同包中混用 `scr*` 与 `s2r*`。
- 本决策不改变原方案的职责拆分、硬边界或阶段顺序。
