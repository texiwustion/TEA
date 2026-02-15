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
