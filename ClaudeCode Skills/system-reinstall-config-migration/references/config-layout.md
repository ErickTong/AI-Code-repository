# AI 工具配置目录的迁移清单

用途：判断哪些内容属于「用户创作、必须迁移」，哪些属于「运行时生成、留档即可」。适用于 `~/.codex`，其它工具目录按同一分类原则处理。

## 一、必迁（用户创作内容）

| 条目 | 说明 | 处理方式 |
|---|---|---|
| `skills/` | 自定义技能（含科研写作、数据绘图、审稿等） | 整目录复制，**排除 `.system/`**（系统内置，新版自带） |
| `memories/` | 记忆主索引 MEMORY.md、memory_summary.md、raw_memories.md、rollout_summaries/ | 复制；`.git/` 可排除（版本历史，不影响读取） |
| `AGENTS.md` | 全局行为准则 | 新目录没有则直接复制；已有则人工合并 |
| `config.toml` | 用户设置 | **绝不整份覆盖**，只摘取与路径无关的段（见下） |
| `rules/` | 命令白名单规则 | 复制；注意其中常含旧绝对路径，需一并改写 |
| `automations/` | 定时任务配置 | 复制前先读 `automation.toml`，确认引用的路径仍有效 |
| `plans/`、`attachments/` | 历史方案与粘贴文本 | 可选归档，体量通常很小 |

## 二、不迁（运行时/缓存/凭据）

- **凭据类**：`auth.json`、`.env`、`cap_sid`、`*.guard`、`*.lock`、config 里含 token/secret 的段。重装后重新登录即可；复制旧凭据既失效又带来泄露风险。
- **会话与数据库**：`sessions/`、`archived_sessions/`、`thread_history_1.sqlite`、`state_5.sqlite`、`logs_2.sqlite`、`session_index.jsonl`、`.codex-global-state.json`、`db-backups/`。这些是历史记录，建议原地留存当档案，不并入新目录。
- **运行时与缓存**：`bin/`、`.sandbox*`、`.tmp/`、`tmp/`、`cache/`、`plugins/`、`node_repl/`、`visualizations/`、`generated_images/`、`vendor_imports/`、`sqlite/`、`shell_snapshots/`。新版会自行重建。
- 体积判断：单个目录上百 MB 且名称属于上述类别时，默认不动。

## 三、config.toml 的合并规则

1. 先备份新机器的 `config.toml`（例如 `config.toml.bak-YYYYMMDD`）。
2. 只迁移**与绝对路径无关**的键：
   - `[desktop]` 下的界面/交互偏好（字号、跟进模式、终端、主题、显示开关）
   - `[features]`、`[memories]` 等功能开关
   - git 类型的 `[marketplaces.*]`（不含本地路径的）
3. **整段跳过**：`[model_providers.*]`、`[mcp_servers.*]`（路径含旧用户名与运行时哈希）、`[projects.*]`（旧工程路径）、`[shell_environment_policy]`（常含明文 API token）、`notify = [...]`、`[windows]`（新版已配置）。
4. TOML **同一张表不能定义两次**：`[desktop]` 若已存在，就在原表内追加键，不要在文件末尾再写一个 `[desktop]`。新增表放在文件末尾即可。
5. 合并后用 `Select-String '^\['` 检查表结构，确认无重复表。
6. 桌面端运行时可能重写 config.toml；改完建议重启应用，并复核新增键是否还在。

## 四、其它工具目录的同构位置

- `~/.workbuddy/`：`SOUL.md`、`IDENTITY.md`、`USER.md`、`MEMORY.md`、`skills/`、`mcp.json`、自动化配置。
- `~/.claude/`：`CLAUDE.md`、`settings.json`、`skills/`。
- `~/.cursor/` + `%APPDATA%\Cursor\`：用户创作在 `~/.cursor/skills-cursor/`、`argv.json`；偏好在 `%APPDATA%\Cursor\User\settings.json`、`keybindings.json`、`snippets/`；登录态、会话与历史在 `User\globalStorage\state.vscdb`、`workspaceStorage\`（不迁）。`extensions\` 按 ID 重装，不复制。判定方法见 SKILL.md「AI IDE 登录态判定」。
- 编辑器/终端：VSCode `settings.json` / `keybindings.json`、PowerShell profile、git 全局配置。
- 通用判据：**纯文本、人写的、体积小 → 迁；二进制/数据库/带用户名绝对路径 → 不迁或改写后再迁。**

## 五、迁移后的路径改写

记忆和技能文件里常出现旧机器的绝对路径，需要按「旧根 → 新根」映射改写。改写前必须用 `Test-Path` 确认新目录确实存在，否则映射就是猜测。详见 `references/pitfalls.md` 与 `scripts/rewrite_paths.ps1`。
