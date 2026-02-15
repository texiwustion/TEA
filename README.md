<p align="center">
  <strong>T  E  A</strong>
</p>

<p align="center">
  <em>Token-Efficient Agent</em>
</p>

<p align="center">
  <sub>Less is more. Context is expensive. Memory is free.</sub>
</p>

---

一个精心设计的 Claude Code 工作流框架。

不追求功能堆砌，只做一件事——**让每一个 token 都物有所值**。

## Philosophy

```
传统模式：把所有东西塞进上下文，然后祈祷它还记得。
TEA：      只留必要的，其余写入文件。随时可丢弃，随时可恢复。
```

三个朴素的信念：

| | 信念 | 实践 |
|---|---|---|
| **壹** | 上下文是稀缺资源 | 激进 compact，指令外置，每轮最小化 |
| **贰** | 文件是最可靠的记忆 | 状态、进度、决策，全部落盘 |
| **叁** | 重活让别人干 | 大输出、大搜索，自动分裂到子进程 |

## Architecture

```
project/
├── CLAUDE.md                    # 行为准则
├── .claude/
│   ├── settings.json            # Hooks & 权限
│   ├── rules/                   # 编码与工作流规则
│   └── skills/                  # 5 个核心技能
│       ├── sprint/              # 启动 & 恢复
│       ├── checkpoint/          # 存档 & 清理
│       ├── delegate/            # 并行委派
│       ├── review-progress/     # 进度汇总
│       └── tokencheck/          # 上下文自检
├── .agent/                      # 运行时记忆（gitignored）
│   ├── state.md                 # 状态机
│   ├── plan.md                  # 执行计划
│   ├── progress.md              # 进度日志
│   ├── decisions.md             # 决策记录
│   ├── scratchpad.md            # 临时笔记
│   └── handoff/                 # 并行任务交接
└── start-agent.sh               # tmux 环境启动
```

## Getting Started

```bash
# 克隆，进入，启动
./start-agent.sh

# 或者直接在项目目录中启动 claude
claude

# 开始一个新任务
/sprint 重构用户认证模块

# 从上次中断的地方继续
/sprint
```

## The Five Skills

| 指令 | 一句话 |
|------|--------|
| `/sprint` | 从零开始，或从断点恢复 |
| `/checkpoint` | 把脑子里的东西存到硬盘上 |
| `/delegate` | 脏活累活交给分身 |
| `/review-progress` | 看看分身们干得怎么样了 |
| `/tokencheck` | 自问：我是不是该减负了？ |

## How It Works

```
/sprint "任务"
    │
    ▼
┌─ WORK LOOP ──────────────────────────┐
│                                       │
│  执行 → 更新状态 → 自检 token         │
│    │                   │              │
│    │              膨胀了？             │
│    │               │  │               │
│    │          YES──┘  └──NO           │
│    │           │         │            │
│    │     /checkpoint     │            │
│    │           │         │            │
│    ◀───────────┴─────────┘            │
│                                       │
│  遇到重操作？ → /delegate → 子进程    │
│       │                               │
│       ▼                               │
│  继续主线，定期 /review-progress       │
└───────────────────────────────────────┘
    │
    ▼
/checkpoint clear → done.
```

## Performance

| 场景 | 节约 |
|------|------|
| 10 步长任务 | ~60% token |
| 测试套件（500 行输出） | 100%（子进程消化） |
| 中断后恢复 | ~95%（3 个小文件 vs 重建全部上下文） |
| 探索性搜索 | ~80%（子代理返回摘要） |

## Optional

```bash
# 降低自动 compact 阈值，更主动地节省 token
export CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=70
```

---

<p align="center">
  <sub>Built for those who believe elegance lies in restraint.</sub>
</p>
