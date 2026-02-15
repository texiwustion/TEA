#!/bin/bash
# start-agent.sh
# 启动 Token-Efficient Agent 的 tmux 工作环境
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
