---
title: M2 授权文件输出与 postfile 规格
doc_id: s2r-m2-file-primitives
version: 0.1.0
status: draft
language: zh-CN
---

# M2 授权文件输出与 postfile

在 R 调用中通过 `s2r_session(output_dir = "...")` 或 `s2r_do(..., output_dir = "...")` 明确指定可信的本地目录。脚本只接受该目录下的普通文件名。目录路径、远程路径、系统特殊名称和链接按授权输出规则拒绝。[安全策略](../../SECURITY.md)

## 文本文件

```stata
file open report using "summary.txt", write
file write report "mean" _tab (r(mean)) _n
file close report
```

支持 `file open handle using filename, write`，可加 `text` 和 `replace`。`file write` 接受普通双引号字符串、`_tab`、`_n` 和括号中的单个表达式，使用 UTF-8 和显式 LF 换行。打开后验证文件名并在会话中暂存内容。`file close handle` 重新核对目标，完整写入完成后才发布文件。关闭前出现可捕获的输出项错误时，当条语句不增加任何内容。没有 `replace` 的文件由独占硬链接发布，碰到同名文件会保留原文件。显式替换使用目标目录内的重命名。底层文件系统须支持这些操作。

支持单个命名句柄。二进制、追加、读取、格式指令、复合引号、`file close _all` 和自动关句柄留待后续验证。脚本结束时未关闭的句柄不会发布文件；使用 R 中保留的会话可继续写入并关闭。[Stata file](https://www.stata.com/manuals/pfile.pdf)

## 结果数据集

```stata
postfile summary estimate n using stats, double
post summary (r(mean)) (r(N))
postclose summary
```

`postfile` 声明普通数值变量，输出缺扩展名时补 `.dta`。`post` 要求每一列对应一个完整的括号表达式，先验证全行再暂存。默认按单精度舍入数值，`double` 保留双精度，`postclose` 写入 DTA 14。普通及扩展缺失可随数值存储。现有文件仅可用 `replace` 显式替换，当前数据集与估计结果不因写出改变。

逐变量类型、字符串结果、`every()`、自动关闭和其他高级形式尚待验证。测试覆盖无权限、路径拒绝、延迟发布、精确制表和换行、错误行隔离、覆盖竞态及 DTA 读回。[Stata postfile](https://www.stata.com/manuals/ppostfile.pdf) · [验收测试](../../packages/s2rcmds/tests/testthat/test-file-primitives.R)
