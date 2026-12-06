#!/bin/bash
# ============================================================
#  dsh-runtime 恢复入口
#  解压二进制依赖 + 调 start-chat.sh 拉起公网聊天
#  用法：bash restore.sh
# ============================================================
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
set -uo pipefail

cd "$(dirname "$0")"

echo "==> 恢复 node24"
if [ ! -x /opt/node24/bin/node ]; then
  mkdir -p /opt
  tar xzf bin/node24.tar.gz -C /opt
fi
echo "[OK] node24 $(/opt/node24/bin/node --version 2>/dev/null || echo '恢复失败')"

echo "==> 恢复 cloudflared"
if [ ! -x /usr/local/bin/cloudflared ]; then
  tar xzf bin/cloudflared.tar.gz -C /tmp
  install -m 755 /tmp/cloudflared /usr/local/bin/cloudflared
  rm -f /tmp/cloudflared
fi
echo "[OK] cloudflared $(cloudflared --version 2>&1 | head -1)"

echo "==> 拉起公网聊天"
bash scripts/start-chat.sh
