#!/bin/bash
# ============================================================
#  dsh-web 公网聊天 · 一键自愈脚本（技能 dsh-web-chat 的核心）
#  功能：自动重装依赖 → 起 cloudflared 隧道 → 起 dsh web → 输出公网链接
#  幂等：依赖已装则跳过；环境重置后重跑即可恢复
# ============================================================
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
set -uo pipefail

PORT="${PORT:-8080}"
LOG=/tmp/dsh-web.log
CF_LOG=/tmp/cloudflared-${PORT}.log

say() { echo -e "\033[1;36m==>\033[0m $*"; }
ok()  { echo -e "\033[1;32m[OK]\033[0m $*"; }

# ---------- 1. 清理旧进程（-x 精确匹配，-f 会误杀脚本自身） ----------
say "清理旧进程"
pkill -x cloudflared 2>/dev/null || true
pkill -x dsh 2>/dev/null || true
sleep 1

# ---------- 2. 依赖：node24 ----------
if [ ! -x /opt/node24/bin/node ]; then
  say "下载 node24"
  cd /tmp
  curl -sL -m 180 -o n24.tar.xz https://nodejs.org/dist/v24.6.0/node-v24.6.0-linux-x64.tar.xz
  tar -xJf n24.tar.xz
  rm -rf /opt/node24
  mv node-v24.6.0-linux-x64 /opt/node24
  rm -rf /opt/node24/include /opt/node24/share /opt/node24/lib/node_modules/npm \
         /opt/node24/CHANGELOG.md /opt/node24/README.md
  rm -f n24.tar.xz
fi
ok "node24 $(/opt/node24/bin/node --version)"

# ---------- 3. 依赖：cloudflared（官方源失败走镜像） ----------
if [ ! -x /usr/local/bin/cloudflared ]; then
  say "下载 cloudflared"
  cd /tmp
  curl -L -m 90 -o cf -sS https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64
  if ! file cf 2>/dev/null | grep -qi ELF; then
    for m in gh-proxy.com ghfast.top ghproxy.net gh.con.sh; do
      curl -L -m 150 -o cf -sS "https://$m/https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"
      file cf 2>/dev/null | grep -qi ELF && break
    done
  fi
  install -m 755 cf /usr/local/bin/cloudflared
  rm -f cf
fi
ok "cloudflared $(cloudflared --version 2>&1 | head -1)"

# ---------- 4. 依赖：dsh（napi 插件要求 node>=24，需 wrapper） ----------
if [ ! -x /usr/local/bin/dsh ]; then
  say "安装 dsh"
  export PNPM_HOME=/usr/local/pnpm-global
  export PATH="$PNPM_HOME:$PATH"
  mkdir -p "$PNPM_HOME"
  pnpm config set global-bin-dir "$PNPM_HOME" 2>/dev/null || true
  pnpm config set allow-build-scripts true 2>/dev/null || true
  pnpm add -g @deepseek-ai/dsh 2>&1 | tail -2
  D=$(find /usr/local/pnpm-global -name bin.js -path '*@deepseek-ai*dsh*' 2>/dev/null | head -1)
  printf '#!/bin/bash\nexec /opt/node24/bin/node "%s" "$@"\n' "$D" > /usr/local/bin/dsh
  chmod +x /usr/local/bin/dsh
fi
ok "dsh 就绪"

# ---------- 5. 起 cloudflared 隧道（带 429 退避重试） ----------
say "启动 cloudflared 隧道"
URL=""
for attempt in 1 2 3 4 5; do
  pkill -x cloudflared 2>/dev/null || true
  sleep 1
  nohup cloudflared tunnel --url "http://127.0.0.1:${PORT}" > "$CF_LOG" 2>&1 &
  sleep 5
  URL=$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$CF_LOG" 2>/dev/null | head -1)
  [ -n "$URL" ] && break
  echo "  隧道第 ${attempt} 次未成功，重试中..."
  pkill -x cloudflared 2>/dev/null || true
  sleep 8
done
if [ -z "$URL" ]; then
  echo "[!] 未拿到公网域名，隧道日志："; cat "$CF_LOG"; exit 1
fi
HOST="${URL#https://}"
ok "隧道域名 $URL"

# ---------- 6. 起 dsh web ----------
say "启动 dsh web"
nohup dsh web --host 127.0.0.1 --port "$PORT" --no-open \
  --public-url "$URL/" --trusted-host "$HOST" > "$LOG" 2>&1 &
sleep 12

TOKEN=$(grep -oE 'token=[A-Za-z0-9_-]+' "$LOG" 2>/dev/null | head -1 | cut -d= -f2)

# ---------- 7. 输出 ----------
echo ""
echo "=============================================="
echo "  聊天链接："
if [ -n "$TOKEN" ]; then
  echo "  ${URL}/?token=${TOKEN}"
else
  echo "  ${URL}/"
fi
echo "=============================================="
