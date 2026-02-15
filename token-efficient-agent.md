# Token-Efficient Self-Managing Agent 设计方案

> 基于 Claude Code + tmux 构建的省 token、文件记忆驱动、自主决策并行的 Agent 工作流

---

## 一、核心设计理念

```
传统模式:  [所有信息堆在上下文] → token 爆炸 → 质量下降
本方案:    [最小上下文] + [本地文件记忆] + [自主分裂并行] → 高效低耗
```

**三大支柱：**

| 支柱 | 策略 | 效果 |
|------|------|------|
| 上下文极简 | 激进 compact/clear，指令外置到文件 | 每轮 token 开销降低 60%+ |
| 文件即记忆 | 状态、进度、决策全部写入本地文件 | 上下文可随时丢弃、恢复 |
| 自主分裂 | 检测到高 token 操作时，spawn 新 claude 进程处理 | 主会话保持轻量 |

---

## 二、文件记忆体系

### 2.1 目录结构

```
project/
├── CLAUDE.md                      # 项目级持久指令（自动加载，< 200 行）
├── CLAUDE.local.md                # 个人偏好（gitignore）
├── .claude/
│   ├── settings.json              # hooks、权限配置
│   ├── settings.local.json        # 个人 settings
│   ├── rules/                     # 模块化规则（按路径自动加载）
│   │   ├── code-style.md
│   │   └── workflow.md
│   └── skills/                    # 技能定义（按需加载，不占常驻 token）
│       ├── delegate/SKILL.md
│       ├── checkpoint/SKILL.md
│       ├── sprint/SKILL.md
│       └── review/SKILL.md
├── .agent/                        # Agent 运行时文件记忆（核心）
│   ├── state.md                   # 当前任务状态机
│   ├── plan.md                    # 当前执行计划
│   ├── progress.md                # 进度跟踪
│   ├── decisions.md               # 决策日志
│   ├── handoff/                   # 并行任务交接区
│   │   ├── task-001.md            # 子任务描述 + 结果
│   │   └── task-002.md
│   └── scratchpad.md              # 临时工作笔记
└── ~/.claude/projects/<proj>/memory/
    ├── MEMORY.md                  # 跨会话记忆索引（自动加载前 200 行）
    ├── patterns.md                # 项目模式
    └── debugging.md               # 调试经验
```

### 2.2 核心文件规范

**`.agent/state.md` — 状态机（compact/clear 后恢复的关键）**

```markdown
# Agent State
## Current Phase: implementing
## Current Task: 重构用户认证模块
## Branch: feature/auth-refactor
## Blocked: false

## Context
- 目标：将 session-based auth 迁移到 JWT
- 关键文件：src/auth/session.ts, src/middleware/auth.ts
- 已完成：JWT 工具函数、token 生成
- 进行中：中间件改写
- 待做：测试、文档

## Parallel Workers
- [tmux:1] 运行测试套件 → 等待结果
- [tmux:2] 空闲

## Next Action
读取 src/middleware/auth.ts 并改写 verify 逻辑
```

**`.agent/progress.md` — 进度日志**

```markdown
# Progress Log

## 2024-01-15 14:30 - JWT 工具函数
- 创建 src/auth/jwt.ts
- 实现 generateToken, verifyToken, refreshToken
- 单元测试通过 ✓

## 2024-01-15 14:45 - [COMPACT]
- 执行 /compact，上下文从 85% 降至 30%
- 恢复点：继续改写 auth middleware

## 2024-01-15 15:00 - [DELEGATED → tmux:1]
- 委派：运行完整测试套件（预计输出 > 500 行）
- 原因：测试输出会撑爆上下文
- 状态：进行中
```

---

## 三、Skills 定义

### 3.1 `/checkpoint` — 状态存档 + 上下文清理

```markdown
# File: .claude/skills/checkpoint/SKILL.md
---
name: checkpoint
description: 将当前工作状态存档到本地文件，然后执行 compact 或 clear 释放上下文。在长任务中定期使用。
user-invocable: true
argument-hint: "[compact|clear] [备注]"
allowed-tools: Read, Write, Edit, Bash, Glob, Grep
---

执行状态存档流程：

1. **读取当前状态**：读取 .agent/state.md 获取上一次存档
2. **汇总本轮工作**：回顾本轮对话中完成的操作，包括：
   - 修改了哪些文件（用 `git diff --name-only` 获取）
   - 做了哪些决策
   - 发现了哪些问题
   - 下一步计划
3. **更新文件**：
   - 更新 `.agent/state.md`：当前阶段、进行中的任务、下一步动作
   - 追加 `.agent/progress.md`：本轮工作摘要
   - 如有重要决策，追加 `.agent/decisions.md`
4. **执行清理**：
   - 如果参数是 `compact` 或未指定：建议用户执行 /compact
   - 如果参数是 `clear`：建议用户执行 /clear
5. **输出恢复指令**：告诉用户下次如何恢复
   - "下次启动后执行 /sprint 即可从断点继续"
```

### 3.2 `/sprint` — 从文件记忆恢复 + 开始工作

```markdown
# File: .claude/skills/sprint/SKILL.md
---
name: sprint
description: 从本地文件记忆中恢复状态并继续执行任务。每次新会话或 clear 后的第一个命令。
user-invocable: true
argument-hint: "[任务描述（可选，新任务时提供）]"
allowed-tools: Read, Write, Edit, Bash, Glob, Grep, Task
---

## 恢复与启动流程

### 如果提供了新任务描述（$ARGUMENTS 非空）：
1. 创建 `.agent/` 目录（如不存在）
2. 将任务分解为步骤，写入 `.agent/plan.md`
3. 初始化 `.agent/state.md` 和 `.agent/progress.md`
4. 开始执行第一个步骤

### 如果未提供参数（恢复模式）：
1. 读取 `.agent/state.md` 获取当前状态
2. 读取 `.agent/progress.md` 获取最近进度（最后 30 行）
3. 读取 `.agent/plan.md` 获取整体计划
4. 检查 `.agent/handoff/` 中是否有已完成的并行任务结果
5. 从 state.md 中的 "Next Action" 继续执行

### 执行过程中的自律规则
- **每完成一个步骤**：更新 .agent/state.md 的 Next Action
- **每 3-5 轮对话**：自问"上下文是否膨胀？"，如果是则执行 /checkpoint compact
- **遇到需要大量输出的操作**：使用 /delegate 委派到子进程
- **遇到需要探索/搜索的操作**：使用 Task(Explore) 子代理，避免探索结果污染主上下文
```

### 3.3 `/delegate` — 自主分裂到并行窗口

```markdown
# File: .claude/skills/delegate/SKILL.md
---
name: delegate
description: 将耗 token 的子任务委派到新的 claude 进程（通过 tmux 或后台），保持主会话轻量。
user-invocable: true
argument-hint: "<任务描述>"
allowed-tools: Read, Write, Edit, Bash
---

## 委派判断标准

以下情况 **应该** 委派：
- 运行测试套件（输出通常 > 200 行）
- 大范围代码搜索/分析（需要读取 > 10 个文件）
- 生成文档或报告
- 代码审查（需要读取大量上下文）
- 批量文件修改（> 5 个文件的相似改动）
- 任何预期输出会超过 100 行的操作

以下情况 **不要** 委派：
- 读写单个文件
- 简单的 git 操作
- 少量代码修改
- 快速查询

## 执行流程

1. **创建任务文件** `.agent/handoff/task-{timestamp}.md`：
   ```markdown
   # Task: {任务描述}
   ## Status: pending
   ## Created: {时间}
   ## Context
   {必要的上下文信息，只传递子任务需要的最小信息}
   ## Instructions
   {具体指令}
   ## Output
   将结果写入本文件的 Result 部分
   ## Result
   (待填写)
   ```

2. **检测 tmux 环境**：
   ```bash
   # 检查是否在 tmux 中
   if [ -n "$TMUX" ]; then
     # 方式 A：tmux 新窗口
     tmux new-window -n "task-{id}" \
       "claude -p '读取 .agent/handoff/task-{id}.md 中的任务并执行，将结果写回该文件的 Result 部分，完成后更新 Status 为 done' --allowedTools 'Read,Write,Edit,Bash,Glob,Grep'"
   else
     # 方式 B：后台进程
     claude -p '读取 .agent/handoff/task-{id}.md 中的任务并执行，将结果写回该文件的 Result 部分，完成后更新 Status 为 done' \
       --allowedTools 'Read,Write,Edit,Bash,Glob,Grep' &
   fi
   ```

3. **更新主状态**：在 .agent/state.md 记录并行任务
4. **继续主线工作**：不等待子任务完成
5. **定期检查**：在后续步骤中检查 handoff 目录中任务状态
```

### 3.4 `/review-progress` — 检查并行任务 + 汇总进度

```markdown
# File: .claude/skills/review-progress/SKILL.md
---
name: review-progress
description: 检查所有并行任务的状态，收集结果，更新整体进度。
user-invocable: true
allowed-tools: Read, Write, Edit, Glob, Grep
---

## 流程

1. 扫描 `.agent/handoff/` 目录下所有 task-*.md 文件
2. 检查每个文件的 Status 字段
3. 对于 status=done 的任务：
   - 读取 Result 部分
   - 将关键结论摘要（不超过 5 行）整合到 .agent/progress.md
   - 将 Status 更新为 archived
4. 对于 status=pending 的任务：
   - 检查对应进程是否仍在运行
   - 如果进程已退出但 status 未更新，标记为 failed
5. 更新 .agent/state.md 中的 Parallel Workers 部分
6. 输出简洁的进度摘要
```

### 3.5 `/tokencheck` — Token 意识自检

```markdown
# File: .claude/skills/tokencheck/SKILL.md
---
name: tokencheck
description: 评估当前上下文负载，自主决定是否需要 compact/clear/delegate。Claude 应在感觉上下文变重时自动调用。
user-invocable: true
allowed-tools: Read, Write, Edit
---

## 自检流程

1. 评估当前对话轮次和内容量
2. 判断策略：

| 信号 | 动作 |
|------|------|
| 对话超过 15 轮且未 compact | 立即 /checkpoint compact |
| 即将执行输出 > 100 行的操作 | 改用 /delegate |
| 任务切换（新的不相关任务） | /checkpoint clear |
| 读取了 > 5 个文件但只需要其中 1-2 个的信息 | /checkpoint compact，下次更精准搜索 |
| 进入探索/调研模式 | 使用 Task(Explore) 子代理而非直接搜索 |

3. 输出决策及理由
```

---

## 四、CLAUDE.md 配置

```markdown
# File: CLAUDE.md （项目根目录，< 200 行）

# Token-Efficient Agent 工作规范

## 工作模式
- 始终使用文件作为记忆，不依赖上下文保留信息
- 每开始工作前先读取 .agent/state.md 获取当前状态
- 每完成一个步骤后更新 .agent/state.md

## Token 节约规则（强制）
- 读文件前先想清楚需要哪个文件，避免大范围探索性读取
- 需要搜索时优先用 Task(Explore) 子代理，而非在主会话中搜索
- 预期输出超过 100 行的操作必须 delegate 到子进程
- 每 3-5 轮对话主动评估上下文膨胀程度
- 长输出的命令结果（测试、编译、lint）应通过子进程执行
- 不需要的文件内容读完即用，不要在后续对话中反复引用

## Compact 指令
当执行 compact 时，保留以下信息：
- 当前任务和阶段（从 .agent/state.md 可恢复，简要即可）
- 未完成的文件修改
- 关键的技术决策
丢弃以下信息：
- 文件的完整内容（需要时重新读取）
- 搜索和探索的中间过程
- 已完成步骤的详细记录（已存入 progress.md）

## 并行工作
- 在 tmux 环境中可使用 /delegate 创建并行任务
- 并行任务通过 .agent/handoff/ 目录交换信息
- 主会话定期用 /review-progress 检查并行任务状态

## 目录约定
- .agent/ — Agent 运行时状态（gitignore）
- .claude/skills/ — 技能定义
- .claude/rules/ — 模块化规则
```

---

## 五、Hooks 配置

```jsonc
// File: .claude/settings.json
{
  "hooks": {
    "PreCompact": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "echo '⚠ 即将 compact。请确认已执行 /checkpoint 将状态存入文件。'"
          }
        ]
      }
    ],
    "SessionStart": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "if [ -f .agent/state.md ]; then echo '检测到 .agent/state.md，建议执行 /sprint 从断点恢复'; fi"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "echo '提醒：如果上一个命令输出很长，考虑下次使用 /delegate 在子进程中执行'"
          }
        ]
      }
    ]
  },
  "permissions": {
    "allow": [
      "Read",
      "Glob",
      "Grep",
      "Write(.agent/**)",
      "Edit(.agent/**)"
    ]
  }
}
```

---

## 六、Workflow 工作流

### 6.1 标准任务流程

```
┌─────────────────────────────────────────────────────────┐
│                    SESSION START                         │
│  1. 自动检测 .agent/state.md                             │
│  2. 用户执行 /sprint [任务] 或 /sprint（恢复）            │
└──────────────────────┬──────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────┐
│                   WORK LOOP                              │
│                                                         │
│  ┌──────────┐    ┌──────────────┐    ┌───────────────┐  │
│  │ 执行步骤  │───▶│ 更新 state.md │───▶│ Token 自检    │  │
│  └──────────┘    └──────────────┘    └───────┬───────┘  │
│       ▲                                       │         │
│       │            ┌─────────────────────┐    │         │
│       │     NO     │ 上下文膨胀？         │◀───┘         │
│       ◀────────────│ (> 15 轮 / > 70%)   │              │
│       │            └─────────┬───────────┘              │
│       │                  YES │                          │
│       │                      ▼                          │
│       │            ┌─────────────────────┐              │
│       │            │ /checkpoint compact │              │
│       │            │ 存档 → compact      │              │
│       │            └─────────┬───────────┘              │
│       │                      │                          │
│       ◀──────────────────────┘                          │
│                                                         │
│  遇到重操作？                                             │
│       │                                                 │
│       ▼                                                 │
│  ┌──────────────────┐     ┌──────────────────────────┐  │
│  │ /delegate         │────▶│ tmux 新窗口 / 后台进程    │  │
│  │ 写入 handoff/     │     │ claude -p 执行子任务      │  │
│  └──────────────────┘     └──────────────────────────┘  │
│       │                                                 │
│       ▼                                                 │
│  继续主线工作，定期 /review-progress                      │
└──────────────────────┬──────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────┐
│                   TASK COMPLETE                          │
│  1. /checkpoint clear                                   │
│  2. 最终结果已在文件中，上下文可安全丢弃                    │
└─────────────────────────────────────────────────────────┘
```

### 6.2 并行委派流程

```
主会话 (tmux:0)                子进程 (tmux:1)              子进程 (tmux:2)
     │                              │                           │
     │  创建 handoff/task-001.md    │                           │
     │─────────────────────────────▶│                           │
     │  tmux new-window claude -p   │                           │
     │                              │ 读取任务                   │
     │  继续主线工作...              │ 执行...                   │
     │                              │                           │
     │  创建 handoff/task-002.md    │                           │
     │─────────────────────────────────────────────────────────▶│
     │  tmux new-window claude -p   │                           │ 读取任务
     │                              │                           │ 执行...
     │  /review-progress            │                           │
     │  检查 handoff/*.md status    │ 写入结果                   │
     │◀─────────────────────────────│ Status: done              │
     │                              │                           │ 写入结果
     │  /review-progress            │                           │ Status: done
     │◀────────────────────────────────────────────────────────│
     │  整合结果到 progress.md      │                           │
     │                              │                           │
```

### 6.3 会话生命周期

```
新任务 ──▶ /sprint "任务描述"
              │
              ▼
         [工作循环] ──── 中途需要暂停 ──▶ /checkpoint clear ──▶ 关闭终端
              │                                                    │
              │                                                    ▼
              │                                          下次打开终端
              │                                                    │
              │                                                    ▼
              │                                            /sprint（无参数）
              │                                                    │
              │◀───────────────────────────────────────────────────┘
              │
              ▼
         任务完成 ──▶ /checkpoint clear ──▶ 清理 .agent/handoff/
```

---

## 七、tmux 环境配置

```bash
# ~/.tmux.conf 补充配置（可选）

# 便于查看子进程的窗口名称
set -g automatic-rename off

# 子进程完成后通知
set -g visual-activity on
setw -g monitor-activity on
```

**启动脚本：**

```bash
#!/bin/bash
# File: start-agent.sh
# 用法: ./start-agent.sh [项目路径]

PROJECT_DIR="${1:-.}"
cd "$PROJECT_DIR"

# 创建 .agent 目录
mkdir -p .agent/handoff

# 确保 .gitignore 包含 .agent/
if ! grep -q '.agent/' .gitignore 2>/dev/null; then
  echo '.agent/' >> .gitignore
fi

# 启动 tmux 会话
SESSION_NAME="agent-$(basename "$PROJECT_DIR")"

tmux new-session -d -s "$SESSION_NAME" -n "main"
tmux send-keys -t "$SESSION_NAME:main" "claude" C-m

# 等待 claude 启动
sleep 2

# 提示用户
echo "Agent 环境就绪！"
echo "  tmux attach -t $SESSION_NAME"
echo "  进入后执行 /sprint 开始工作"
```

---

## 八、环境变量 & 优化配置

```bash
# ~/.zshrc 或 ~/.bashrc 中添加

# 降低自动 compact 阈值（默认 95%，改为 70% 更主动地节省）
export CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=70

# 确保自动记忆开启
export CLAUDE_CODE_DISABLE_AUTO_MEMORY=0
```

---

## 九、使用示例

### 示例 1：开始新任务

```
用户: /sprint 重构用户认证模块，从 session 迁移到 JWT

Agent:
  1. 创建 .agent/plan.md（分解为 5 个步骤）
  2. 初始化 .agent/state.md
  3. 开始执行第 1 步：分析现有 session 代码
  4. 用 Task(Explore) 搜索相关文件（不污染主上下文）
  5. 修改代码...

（5 轮对话后）

Agent（自检）: 上下文已积累较多探索结果，执行 /checkpoint compact
  → 状态存入文件 → /compact "保留当前修改进度和下一步计划"

（继续工作，需要运行测试）

Agent: 测试套件预计输出 > 200 行，执行 /delegate
  → 创建 handoff/task-001.md
  → tmux 新窗口启动 claude -p 运行测试
  → 主会话继续下一步骤

（3 轮后）

用户: /review-progress
Agent: task-001 已完成，3 个测试失败，关键信息已摘录到 progress.md
```

### 示例 2：中断后恢复

```
（新终端、新会话）

用户: /sprint

Agent:
  1. 检测到 .agent/state.md
  2. 读取状态：Phase=implementing, Task=JWT中间件改写
  3. 读取 progress.md：上次完成了 JWT 工具函数
  4. 检查 handoff/：无待处理任务
  5. 从 "Next Action: 改写 verify 逻辑" 继续
```

---

## 十、Token 节约效果估算

| 场景 | 传统模式 token | 本方案 token | 节约率 |
|------|---------------|-------------|--------|
| 10 步任务全程不 compact | ~200k | ~80k（分 3 段 compact） | 60% |
| 运行测试（500 行输出） | +50k 常驻上下文 | +0（子进程处理） | 100% |
| 任务中断恢复 | 重新建立全部上下文 | 读取 3 个小文件 ~2k | 95% |
| 探索性搜索 | 10 个文件内容留在上下文 | Task(Explore) 仅返回摘要 | 80% |
| 多步骤复杂任务 | 每步累积上下文 | 每 3-5 步 compact 一次 | 50-70% |

---

## 十一、快速启动检查清单

- [ ] 创建项目 `CLAUDE.md`（复制第四节内容）
- [ ] 创建 `.claude/skills/` 下的 4 个 skill 文件
- [ ] 创建 `.claude/settings.json`（复制第五节 hooks 配置）
- [ ] 将 `.agent/` 加入 `.gitignore`
- [ ] （可选）配置 tmux 环境和启动脚本
- [ ] （可选）设置 `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=70`
- [ ] 启动 claude，执行 `/sprint "你的任务"`
