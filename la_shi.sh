#!/bin/bash
# 拉屎脚本 🚽
# 每 INTERVAL 秒写一坨"屎"文件（内容：你好），
# 写满 10 坨就冲水删光，然后重来，无限循环。
set -u

DIR="${POOP_DIR:-./shits}"      # 存放目录，默认当前目录下的 shits/
INTERVAL="${POOP_INTERVAL:-60}" # 间隔秒数，默认 60 秒（一分钟一坨）

COUNT=0
mkdir -p "$DIR"

while true; do
  COUNT=$((COUNT + 1))
  FILE="$DIR/poop_${COUNT}.txt"
  printf '你好\n' > "$FILE"
  echo "[$(date '+%F %T')] 拉了第 ${COUNT} 坨 💩 -> ${FILE}"

  if [ "$COUNT" -ge 10 ]; then
    echo "[$(date '+%F %T')] 满 10 坨，冲水 🚽 全部删掉，重来！"
    rm -f "$DIR"/poop_*.txt
    COUNT=0
  fi

  sleep "$INTERVAL"
done
