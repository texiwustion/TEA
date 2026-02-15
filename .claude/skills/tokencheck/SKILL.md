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
