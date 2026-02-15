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
