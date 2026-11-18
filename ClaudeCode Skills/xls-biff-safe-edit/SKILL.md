---
name: xls-biff-safe-edit
description: 安全编辑老式 .xls（OLE2/BIFF8）——局部清空或改写单元格，同时完整保留公式、样式、合并单元格与模板结构。当需要在 .xls 上做「只清数据、留模板」或精确改值，且不能依赖 Excel/WPS 界面时使用。
agent_created: true
---

# 老式 .xls 的 BIFF 记录级安全编辑

## 何时用

- 文件头为 `D0 CF 11 E0 A1 B1 1A E1`（真正的 OLE2 `.xls`，不是伪装的 HTML/CSV）
- 需求要求**保留公式与格式**（例如清空订单表已填行、改为空白模板）
- `openpyxl` 打不开 `.xls`；`xlutils.copy` 会把公式降为缓存值，导致模板失效；Excel COM 不可用或不希望启动 GUI 进程

## 环境准备

- 隔离 venv：`C:\Users\ASUS\.workbuddy\binaries\python\envs\default`
- 依赖：`xlrd`（读取 + `compdoc`）、`olefile`（原位写回）
- PowerShell 工具常常不回显 stdout：把结果写进临时 `.txt`，再用 Read 工具读取
- `pip install` 的 stderr notice 会让 PowerShell 报 exit=1，实际可能已装好；用 `import` 验证而不是看退出码

## 流程

1. **先备份**原文件到同目录（带时间戳），并断言备份大小与原文件一致
2. 读 BIFF 流：`olefile.OleFileIO(p).openstream('Workbook').read()`，或 `xlrd.compdoc.CompDoc(raw).locate_named_stream('Workbook')` → 返回 `(mem, offset, size)`
3. 遍历记录：每条 = 4 字节头 `struct.unpack_from('<HH', ...)`（opcode, payload 长度）+ payload；整条原样保留，只替换目标记录
4. **按 BOF 计数区分 substream**：`0x0809` 每出现一次加一，1=workbook globals，2=第 1 个 sheet，3=第 2 个 sheet…。**多个 sheet 会有相同的行号**，不分层就会误删别的表
5. 常用单元格 opcode：`FORMULA 0x0006`、`BLANK 0x0201`、`NUMBER 0x0203`、`LABEL 0x0204`、`LABELSST 0x00FD`、`BOOLERR 0x0205`、`RK 0x027E`、`MULRK 0x00BD`、`MULBLANK 0x00BE`
6. 清空数据的替换规则（**保留 XF 样式索引**）：
   - `LABELSST` → `BLANK`：`struct.pack('<HHH', row, col, xf)`
   - `MULRK` → `MULBLANK`：payload = `row, first_col, [xf...], last_col`，其中第 i 个 xf 在原 payload 的 `4 + 6*i`；`n = last_col - first_col + 1`
   - `FORMULA` **只把 `payload[6:14]` 的缓存结果置 0**（不要动 rgce 公式本体）；汇总单元格（如总数）同样处理
   - 已经是 `BLANK`/`MULBLANK` 的、以及序号列数值，一律不动
7. **先断言改动计数**符合预期（例如 28 行 × 4 个文本列 = 112）再写盘
8. 新流通常更短：末尾补 `0x00` 到**与原流等长**；`olefile.OleFileIO(p, write_mode=True).write_stream('Workbook', new_stream)`（该方法强制等长，否则抛 ValueError）。尾部 0 落在最后一个 EOF 之后，Excel/xlrd 会忽略
9. **验收**：逐格对比备份（值 + cell_type），断言所有差异都在预期区域；统计 `FORMULA` 记录数不变；核对 merged_cells、sheet 名、文件大小一致

## 坑

- xlrd 2.x 没有 `CompDoc.get_stream`，只有 `locate_named_stream`
- 不清公式缓存的话，xlrd 和 Excel 都会读到旧值（例如清了序列但碱基数还显示 20）
- `sheet-agent` 子代理可能没挂载表格 MCP 写入工具，只做只读检查就返回；委派后**必须自己验收字节是否真的变了**（trust but verify）
- 技能路由：`tencent-docs-sheet-generation` 只适用于「从零生成新 xlsx」；有源 `.xls/.xlsx/.csv` 的编辑场景应走 `tencent-docs-sheetagent`
- 验收只在 xlrd 层完成的话，要向用户说明「未在 Excel/WPS 中实际打开验证」这一残余风险

## 写入新字符串（不只是清空）

- 若单元格原本是 `BLANK`，要写成文本就得换成 `LABELSST`（`row, col, xf, isst`），`isst` 指向 SST 索引
- SST 记录 `0x00FC`：payload 头 8 字节为 `cstTotal`（引用总数）、`cstUnique`（唯一串数），之后是 `XLUnicodeRichExtendedString`：`cch(2) + flags(1) + 字符数据`。纯 ASCII 用 `flags=0`（压缩 8-bit）
- 追加 N 个新串时：`cstTotal += N`、`cstUnique += N`，新串索引从原 `cstUnique` 开始；把编码后的字节接在 SST payload 末尾。单条 BIFF 记录上限 8224 字节，超出才需要拆 `CONTINUE`（拆时每个 CONTINUE 首字节是 grbit，字符串跨块要重写编码标志）
- 若目标文本**已存在于 SST**（例如模板里原有的 `HAP`），不要追加新串：让 `LABELSST` 直接指向已有索引，只把 `cstTotal += 新增引用数`，`cstUnique` 不变，SST 记录长度也不变 → 这种情况下 BOUNDSHEET 偏移不用改
- 清空时变成 `MULBLANK` 的数值列可用 `MULRK`(0x00BD) 写回：`row, first_col, [xf(2)+rk(4)]×n, last_col`；小整数用 RK 编码 `(value << 2) | 0x02`（fInt 位），xf 沿用原 `MULBLANK` 里的值
- ⚠️ **在 global substream 里加长 SST 会推后所有 sheet 的 BOF 偏移，必须同步修正 `BOUNDSHEET`(0x0085) 的 `lbPlyPos`（payload 前 4 字节）**，否则 xlrd 报 `Expected BOF record`。做法：两遍处理——先重建所有记录并算出「旧偏移→新偏移」映射，再按映射改写每个 BOUNDSHEET 的目标偏移（长度不变，可放在偏移计算之后）
- 公式缓存值用 `struct.pack('<d', value)` 写进 `FORMULA` payload 的 `[6:14]`，这样不重算也能读到正确结果

## 与 editor_sdk（tencent-local-office-edit）共存时的坑

- `save_file` 对 `.xls` 可能写出 **ZIP/xlsx 内容但保留 .xls 扩展名**（文件头变成 `504b0304`，体积骤降）。Excel/WPS 会报「格式与扩展名不符」。用该通道保存老式 .xls 后**必须校验文件头**，必要时从基线恢复
- PowerShell 捕获含中文的 CLI 输出会因 GBK 崩掉或乱码：`PYTHONIOENCODING=utf-8` + 用 Python 子进程 `capture_output()` 解码后写 UTF-8 文件，再用 Read 读取，最稳
- 编辑器对**共享公式**的重算常不完整（只有每组主公式会更新），缓存值可能显示旧值；最终以磁盘里的公式本体和缓存值为准
- 改完磁盘文件前先 `close_file` 释放旧编辑器实例，避免它后续保存时把修好的 .xls 再次覆盖；收尾用 `present_files` 重新打开
