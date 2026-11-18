# 实战踩坑清单（Windows / PowerShell）

本清单来自一次完整的 `.codex` 目录迁移，按「会不会真的卡住」排序。

## 1. 命令输出可能整个被吞

某些会话里 PowerShell 的 `Write-Output` / `echo` 完全不回显（exit code 仍是 0）。
对策：把结果 `Add-Content` / `Set-Content` 到工作区临时文件，再用 Read 工具读取；脚本本身也应把报告写到文件并打印路径。
不要因为"没输出"就断定目录不存在或命令失败。

## 2. PowerShell 5.1 语法限制

不可用 `&&`、`||`、三元 `?:`、`??`、`?.`。链式执行用 `A; if ($?) { B }`。
字符串里写正则反斜杠要用单引号；`-replace` 的第二个参数是 .NET 替换串，`$` 有特殊含义，替换含 `$` 的路径时要先 `.Replace('$','$$')`。
`"...{0}" -f x` 作为方法参数时必须整体加括号：`$list.Add(("..." -f $x))`。

## 3. 路径的三种写法必须一起改

同一份 Markdown 里可能同时出现：
- 单反斜杠 `C:\Users\tonglu`
- 正斜杠 `C:/Users/tonglu/.cache/...`
- Markdown 转义双反斜杠 `C:\\Users\\tonglu\\...`

只替换第一种会留下残留。大小写也可能不同，统一用 IgnoreCase 的正则。
`rewrite_paths.ps1` 已自动为每条映射生成三种变体。

## 4. 写文件用 UTF-8 无 BOM

`[System.IO.File]::WriteAllText($p, $text, (New-Object System.Text.UTF8Encoding($false)))`
批量改写中文文档后，用 Grep 复查旧路径命中数，应为 0。

## 5. 个人文件安全规则

- 盘点阶段**只读**：只生成清单（路径、大小、时间），不移动、不改名、不删除。
- 任何修改前先备份（`Copy-Item -Recurse` 到同级的 `.bak-YYYYMMDD`）。
- 需要删除/移动时，先列出全部受影响路径并显式确认；优先用回收站而非 `Remove-Item -Force`。
- 不对 Desktop / Downloads / Documents / 系统盘根目录做递归删除。

## 6. 凭据不要在报告里回显

清单脚本只记录「哪个文件、第几行」疑似含密钥，不打印值。
最终回复里同样不要复述 token 内容，只说明位置和处置建议。

## 7. 其它易忽略点

- `robocopy` 退出码 0–7 都是成功，`>= 8` 才是失败；用 `/NFL /NDL /LOG:` 避免刷屏。
- 旧配置里 `[projects.*]` 的工程路径可能指向已不存在的盘符，跳过而不是照抄。
- 记忆文件中的历史 `cwd=...` 会话目录，改写用户名后在新机器上仍可能不存在 —— 这是历史记录，不是错误，无需强造目录。
- 合并配置后应用可能重写配置文件；重启后再抽查一次关键键。
- 判断目录大小时，对上百 MB 的 `sessions/`、`visualizations/` 等先归类再决定是否复制，避免无谓搬运。

## 9. SSH 私钥迁移：先判口令，再谈免密

- 不要把「复制 `id_ed25519`」当成「已经免密」。先判加密状态：`ssh-keygen -y -P '' -f <key>`，exit 0 = 无口令，非 0 = 带 passphrase；更可靠的是解析 OpenSSH 私钥头的 `cipher`/`kdf` 字段（只输出算法名，不碰密钥内容，例如 `cipher=aes256-ctr kdf=bcrypt` 即已加密）。
- 三种状态取舍：明文私钥 = 彻底免输但文件泄露即失守；加密私钥 = 安全但每次要口令；加密 + ssh-agent = 折中（每次 Windows 登录后首次输一次）。
- 加/改口令：`ssh-keygen -p -f <key>` 交互式执行；提高 KDF 轮数用 `-a 100`；新密钥用 `ssh-keygen -t ed25519 -a 100`。**不要用 `-P/-N` 把口令写进命令行**（会留在命令历史与进程列表）。改口令只改私钥文件，公钥和服务器 `authorized_keys` 不变。
- Windows 上 `ssh-keygen -p` 重写文件会重置 ACL，之后必须重跑 `icacls <key> /inheritance:r` 与 `/grant:r "<user>:F"`，否则 ssh 报 `UNPROTECTED PRIVATE KEY FILE`。
- 合并 ssh config 只追加旧独有的 Host 段、不整份覆盖；用 `ssh -G <host>` 验证解析结果与默认 identityfile 列表（确认含 `~/.ssh/id_ed25519`），全程不联网。