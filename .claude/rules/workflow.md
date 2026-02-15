# Workflow Rules

## Task Execution
- 开始任务前先理解全貌，再动手执行
- 每个步骤完成后更新 .agent/state.md
- 大操作前先评估 token 开销

## Context Management
- 每 3-5 轮对话进行一次 token 自检
- 探索性搜索使用 Task(Explore) 子代理
- 输出超 100 行的操作使用 /delegate

## Parallel Work
- 子任务通过 .agent/handoff/ 目录交换信息
- 主会话不等待子任务完成
- 定期使用 /review-progress 检查进度
