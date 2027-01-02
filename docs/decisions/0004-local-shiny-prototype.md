---
title: ADR-0004 以本地 Shiny 验证首个零基础分析原型
doc_id: s2r-adr-0004
adr: 0004
version: 1.0.0
status: accepted
date: 2027-01-02
language: zh-CN
---

# ADR-0004 以本地 Shiny 验证首个零基础分析原型

## 决策

采用本地 Shiny 应用交付首个图形化原型。Shiny 在 R 进程中提供反应式会话、浏览器文件导入和下载。RStudio 可直接运行应用，仓库启动脚本默认绑定本机回环地址。界面使用随仓库交付的样式和脚本，应用运行无需外部服务。[Shiny 本地运行接口](https://shiny.posit.co/r/reference/shiny/latest/runapp.html)

工作台使用结构化操作选择数据和变量。同一套 S2R+ 运行时和命令处理器计算原型的描述统计与线性回归。界面把用户选择映射到固定的列和命令，项目的源码解释规则继续适用。

## 取舍

本地 Shiny 便于用同一 R 环境验证界面、统计与导出，支持把 R 会话测试加入现有 CI。安装仍需 R 和项目依赖，打包安装器与跨平台分发由后续工作台阶段验证。清洗和分析状态存于当前会话，首个报告用于分享结果，项目持久化与完整回放另行验收。

[工作台规格](../specs/beginner-workbench.md) · [产品路线图](../product-roadmap.md)
