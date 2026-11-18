---
name: system-reinstall-config-migration
description: 用于 Windows 重装系统前后，备份与迁移 AI 工具的用户配置目录（.codex、.workbuddy、.claude 等）中的 skills、memories、AGENTS.md/CLAUDE.md、规则、定时任务与配置文件。覆盖重装前的只读盘点与备份清单、重装后的差异对比、选择性迁移、旧路径批量改写、凭据处理与逐项校验。当用户提出「重装系统前要备份什么」「系统装好了把旧配置迁过来」「旧用户目录里的 skill / 记忆 / 配置还能不能用」「把旧路径改成新目录」时应使用本技能。
agent_created: true
---

# 系统重装：配置备份与迁移

## Overview

把「重装前该留什么」和「重装后该怎么迁」固化成两阶段流程。核心判据：**纯文本、人写的、体积小 → 迁；二进制 / 数据库 / 缓存 / 带旧用户名绝对路径 → 不迁或改写后再迁**。以 `.codex` 为完整实例，同一原则适用于 `.workbuddy`、`.claude` 等目录。

## 触发场景

- 重装前：「要重装系统了，帮我看看哪些配置需要备份」
- 重装后：「旧目录在 F:\... 和 E:\...，看看有什么值得迁到新目录」
- 迁移收尾：「记忆和技能里的旧路径改成新的」

先确认当前处于哪个阶段，再只执行对应阶段；两个阶段之间可能隔了数天甚至换过会话，所以**备份清单必须落盘成文件**，不能只靠对话记忆。

## 铁律（每一步都适用）

- 盘点阶段只读：只生成清单（路径、大小、时间），不移动、不改名、不删除任何原文件。
- 任何修改前先备份，备份放在被改目录的同级（`.bak-YYYYMMDD`），并告诉用户位置。
- 不整份复制含凭据的文件（`auth.json`、`.env`、`config` 里的 token 段）；报告里只写「哪个文件第几行」，不回显值。
- 不整份覆盖新机器的 `config.toml`／`settings.json`：先备份，再只合并与路径无关的键。
- 路径映射必须先用 `Test-Path` 验证新目录真实存在，禁止凭猜测写映射。
- 每次替换前后都计数校验，最终旧路径残留必须为 0。
- 涉及删除或移动个人文件时，先列出全部受影响路径并取得显式确认。

## 阶段 A：重装前（备份）

1. **确认备份目标盘**。列出所有盘符与剩余空间，选一个不会被格式化的盘。把结果写进报告。
2. **只读盘点**每个要保留的配置目录：
   `powershell -File scripts/inventory_config.ps1 -ConfigDir 'C:\Users\<old>\.codex' -ReportPath '<backup-drive>\inventory.txt'`
   报告含顶层条目与体积、用户创作内容清单、敏感文件位置、当前盘符表。
3. **执行备份**：
   `powershell -File scripts/backup_config.ps1 -ConfigDir 'C:\Users\<old>\.codex' -BackupRoot '<backup-drive>\pre-reinstall-backup'`
   默认排除运行时缓存/会话数据库；确需全量时加 `-Full`。先用 `-WhatIf` 预览。
4. **验收与补记**：核对 `MANIFEST.md` 的条目数与实际目录一致；在 MANIFEST 的「Post-reinstall notes」里补上新用户名预案、旧盘符对应的数据内容、稍后要合并的配置项。
   成功标准：报告 + MANIFEST + 备份目录三者齐全，且备份盘不在系统盘。

补充：额外备份不在配置目录里但用户点名要留的东西（如 Obsidian 库、科研数据目录），并在 MANIFEST 里登记其原路径，供阶段 B 建立映射。

## 阶段 B：重装后（迁移）

1. **定位与对比**。确认旧目录和新目录都存在，分别列出顶层结构与体积；重点比较 `skills/`、`memories/`、`AGENTS.md`、`config.toml` 的有无与新旧。多个旧目录时先按修改时间判定哪个是最新主目录，旧备份只作补充。
2. **出分级清单**（只出清单，不动文件）：必迁 / 可选归档 / 不迁三类，逐条给大小和理由；同时列出凭据与缓存类风险。判定依据见 `references/config-layout.md`。
3. **取得确认后执行选择性复制**。复制用户创作目录（skills 排除 `.system`，memories 排除 `.git`），复制全局指令文件；不改已有文件。
4. **合并配置**。备份新配置，仅追加与路径无关的键；TOML 同表不可重复定义；跳过 `[projects.*]`、`[mcp_servers.*]`、token 段。详见 `references/config-layout.md`。
5. **建立路径映射**。从盘点报告和 MANIFEST 取出旧根路径，逐条 `Test-Path` 验证新根存在；按 `assets/path-mapping.example.json` 写映射文件（必要时给旧路径加尾部反斜杠避免误匹配）。
6. **批量改写**：
   `powershell -File scripts/rewrite_paths.ps1 -TargetDir 'C:\Users\<new>\.codex\memories' -MappingFile '.\path-mapping.json' -DryRun`
   预览无误后去掉 `-DryRun` 正式执行。脚本自动处理单反斜杠、正斜杠、Markdown 双反斜杠三种变体，并自动备份。
7. **逐项校验**：旧路径残留 0；迁移后目录的条目数/体积与清单一致；配置表结构无重复；Grep 抽查记忆内容可读、编码正常。提醒用户重启应用，因为桌面端可能重写配置文件。
   成功标准：所有必迁项在新目录可见、旧路径零残留、备份文件齐全、用户知道重启后要复核什么。

## 补充：AI IDE（Cursor / VSCode 系）登录态判定

阶段 B 盘点时**先判登录态，再谈文件搬运**，否则容易把已登录的新环境覆盖掉。

- **位置**：登录态不在 `~/.cursor`，而在 `%APPDATA%\Cursor\User\globalStorage\state.vscdb`（SQLite，`ItemTable` 表）、同目录 `storage.json`，以及应用根 `Local State`。`~/.cursor` 只放 `skills-cursor/`、`projects/`、`extensions/` 和根级小文件。
- **方法**：把 `state.vscdb` 连同 `-wal/-shm` 复制一份，再用 `sqlite3.connect('file:...?mode=ro', uri=True)` 只读查询；只输出键名、长度、形态、新旧值是否相等的布尔，以及 JWT 的 `exp`，不输出值。
- **判定**：新环境已有未过期 `cursorAuth/accessToken` → 登录态无需迁；两边 `cachedEmail` 不等 → 是不同账号，只能退出后重新登录，不能靠复制文件换账号；旧 token 的 `exp` 已过 → 复制过去也无效。
- **插件认证**：`secret://*` 的值是 `{"type":...,"data":[...]}` 加密 Buffer，解密密钥来自 `Local State.os_crypt.encrypted_key`（DPAPI，绑定旧账户 SID，可用 `AppData\Roaming\Microsoft\Protect\<SID>` 佐证）。跨账户不可解密 → 让用户重新授权 GitHub / 插件 / MCP OAuth。
- **扩展**：`extensions\extensions.json` 含旧用户绝对路径，**不要复制 extensions 目录**；导出插件 ID 清单，在扩展市场按 ID 重装（顺带升级版本）。
- **仍可迁的只有纯文本**：`User\settings.json`（白名单合并，别整份覆盖）、`User\keybindings.json`、用户自建 `skills-cursor\…\SKILL.md`。

## 常见偏差

- 旧目录在备份盘上、新目录在 C 盘：不要就地"整理"旧目录，它同时是档案。
- 多个旧版本内容重叠：以最新主目录为准，旧版只取独有项（例如某个 automation）。
- 记忆里历史 `cwd` 子目录改写后仍不存在：属正常，不要凭空建目录。
- 命令无输出：见 `references/pitfalls.md` 第 1 条，把结果写文件再读。

## Resources

- `scripts/inventory_config.ps1` — 只读盘点，输出体积、内容清单、敏感文件位置、盘符表。
- `scripts/backup_config.ps1` — 选择性备份 + MANIFEST.md；支持 `-Full` 与 `-WhatIf`。
- `scripts/rewrite_paths.ps1` — 路径批量改写，支持 `-DryRun`、自动备份、自动校验。
- `assets/path-mapping.example.json` — 路径映射模板。
- `references/config-layout.md` — 哪些迁、哪些不迁，以及 config.toml 合并规则。
- `references/pitfalls.md` — Windows / PowerShell 实战踩坑与编码、安全约束。
