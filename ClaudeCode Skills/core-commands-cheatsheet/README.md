# core-commands-cheatsheet

Claude Code skill:为生信分析项目的主流程脚本生成**核心命令速查 md**——保留原流程与参数、省略工程逻辑、附中文通俗解释,供人工直观核对。

## 功能

输入一个流程编排脚本(如 `04run_rnaseq.sh`),生成同目录同前缀的 `04run_rnaseq_core_commands.md`:

- **开头总览**:生物学问题一句话 + 技术原理一句话 + 数据流 ASCII 图
- **每步引用块解释**:做什么、为什么需要、输入来自哪步、输出给哪步(前后连贯)
- **核心命令**:省略开关判断/目录创建/日志重定向/并行调度;变量内插为实际路径;每个参数附中文注释(作用 + 是否与参考项目一致)
- **参数差异表**:结尾逐条列出与参考项目的差异;完全一致也明确写"无差异"
- 头部注明"仅供人工核对,不可直接执行"
- 生成后强制逐项核对:命令与参数必须与实际脚本完全一致

## 安装

> **注意**:不要用 `cp -r <目录> ~/.claude/skills/`——若目标目录已存在,会嵌套成
> `~/.claude/skills/core-commands-cheatsheet/core-commands-cheatsheet/`,skill 静默失效。
> 复制时务必用 `cp -rT`(GNU coreutils,`--no-target-directory`)。

### 方式一(推荐):直接克隆独立仓库

```bash
git clone --depth 1 https://github.com/ErickTong/core-commands-cheatsheet.git \
  ~/.claude/skills/core-commands-cheatsheet
```

目标目录已存在且非空时 `git clone` 会直接报错拒绝(不会嵌套覆盖),安全。

### 方式二:从 AI-Code-repository 安装

```bash
git clone --depth 1 https://github.com/ErickTong/AI-Code-repository.git /tmp/ai-code-repo
mkdir -p ~/.claude/skills
cp -rT "/tmp/ai-code-repo/ClaudeCode Skills/core-commands-cheatsheet" \
  ~/.claude/skills/core-commands-cheatsheet
```

临时克隆放在 `/tmp`,不要整仓克隆进 `~/.claude/skills/`(多层嵌套目录会被扫描器误读)。

### 方式三:.skill 分发包

```bash
unzip core-commands-cheatsheet.skill -d ~/.claude/skills/
```

安装后重启 Claude Code 会话生效。对话中说"给 xxx.sh 生成核心命令速查"即可触发。

重启 Claude Code 会话后生效。对话中说"给 xxx.sh 生成核心命令速查"即可触发。

## 触发时机

仅当用户明确提出需求时生成(核心命令速查 / 极简命令展示 / 命令核对文档等),不会主动为脚本生成。
