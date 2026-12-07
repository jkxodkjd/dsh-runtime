#!/bin/bash
# ============================================================
#  dsh-web 公网聊天 · 一键恢复脚本（v2 完整版）
#  环境重置后，只需执行这一条：bash recover.sh
#  自动完成：装 node24 → 装 cloudflared → 装 dsh → 配模型 → 起隧道 → 起 web → 输出链接
#
#  ⚠️ 密钥不写死在脚本里（避免公开泄露），通过环境变量注入：
#      export DEEPSEEK_API_KEY="..."  GH_TOKEN="..."  后再执行本脚本
# ============================================================
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/home/user
export PNPM_HOME=/usr/local/pnpm-global
export PATH="$PNPM_HOME:$PATH"

# ---------- 用户自定义模型配置（teleai maas） ----------
# 密钥由环境变量注入，不硬编码
API_KEY="${DEEPSEEK_API_KEY:-}"
BASE_URL="https://api-maas.teleai.com.cn/v1"
MODEL_ID="xing4.1-preview"

# GitHub 备份仓库（二进制用）
GH_TOKEN="${GH_TOKEN:-}"
GH_REPO="jkxodkjd/dsh-runtime"
# 镜像源（按顺序尝试）
MIRRORS=(
  "https://gh-proxy.com"
  "https://ghfast.top"
  "https://ghproxy.net"
  ""
)

log(){ echo "[$(date +%H:%M:%S)] $*"; }

# ---------- 1. 装 node24 ----------
if [ ! -x /opt/node24/bin/node ]; then
  log "安装 node24 ..."
  mkdir -p /opt
  ok=0
  for m in "${MIRRORS[@]}"; do
    url="${m}/https://raw.githubusercontent.com/${GH_REPO}/master/bin/node24.tar.gz"
    [ -z "$m" ] && url="https://raw.githubusercontent.com/${GH_REPO}/master/bin/node24.tar.gz"
    if curl -sL -m 120 -o /tmp/node24.tar.gz "$url" && [ -s /tmp/node24.tar.gz ]; then
      tar xzf /tmp/node24.tar.gz -C /opt && ok=1 && break
    fi
    log "  镜像失败，换下一个: ${m:-直连}"
  done
  if [ "$ok" = "0" ]; then
    log "  备份仓库失败，改官方源下载 node-v24.6.0 ..."
    curl -sL -m 180 -o /tmp/node24.tar.xz "https://nodejs.org/dist/v24.6.0/node-v24.6.0-linux-x64.tar.xz" \
      && mkdir -p /opt/node24 && tar xJf /tmp/node24.tar.xz -C /opt/node24 --strip-components=1
  fi
  rm -f /tmp/node24.tar.gz /tmp/node24.tar.xz
fi
NODE_VER=$(/opt/node24/bin/node --version 2>/dev/null || echo "失败")
log "node24: $NODE_VER"

# ---------- 2. 装 cloudflared ----------
if [ ! -x /usr/local/bin/cloudflared ]; then
  log "安装 cloudflared ..."
  ok=0
  for m in "${MIRRORS[@]}"; do
    url="${m}/https://raw.githubusercontent.com/${GH_REPO}/master/bin/cloudflared.tar.gz"
    [ -z "$m" ] && url="https://raw.githubusercontent.com/${GH_REPO}/master/bin/cloudflared.tar.gz"
    if curl -sL -m 120 -o /tmp/cf.tar.gz "$url" && [ -s /tmp/cf.tar.gz ]; then
      cd /tmp && tar xzf cf.tar.gz && install -m 755 cloudflared /usr/local/bin/cloudflared && ok=1 && break
    fi
    log "  镜像失败，换下一个: ${m:-直连}"
  done
  rm -f /tmp/cf.tar.gz /tmp/cloudflared
fi
log "cloudflared: $(cloudflared --version 2>&1 | head -1)"

# ---------- 3. 装 dsh ----------
if ! command -v dsh >/dev/null 2>&1; then
  log "安装 dsh (pnpm) ..."
  command -v pnpm >/dev/null 2>&1 || npm install -g pnpm >/dev/null 2>&1
  mkdir -p "$PNPM_HOME"
  pnpm config set global-bin-dir "$PNPM_HOME" >/dev/null 2>&1
  pnpm config set allow-build-scripts true >/dev/null 2>&1
  pnpm add -g @deepseek-ai/dsh 2>&1 | tail -3
  pnpm approve-builds -g >/dev/null 2>&1 || true
fi
DSH_BIN=$(find "$PNPM_HOME" -name bin.js -path '*@deepseek-ai*dsh*' 2>/dev/null | head -1)
if [ -n "$DSH_BIN" ]; then
  printf '#!/bin/bash\nexec /opt/node24/bin/node "%s" "$@"\n' "$DSH_BIN" > /usr/local/bin/dsh
  chmod +x /usr/local/bin/dsh
fi
log "dsh: $(dsh --version 2>&1 | head -1)"

# ---------- 4. 配置模型端点 ----------
log "配置模型端点 ($MODEL_ID) ..."
mkdir -p "$HOME/.dsh/profiles/web"
cat > "$HOME/.dsh/profiles/web/cordis.patch.yml" <<EOF
- id: ui-settings-general
  name: "@deepseek-ai/dsh-client-ui-settings-general"
  config:
    welcomeNoticeVersion: 2026-09-28.1

- id: llm-deepseek
  name: "@deepseek-ai/dsh-llm-deepseek-api-key"
  config:
    baseURL: "$BASE_URL"
    models:
      - id: "$MODEL_ID"
        name: "$MODEL_ID"

- id: agent-default-model
  name: "@deepseek-ai/dsh-agent-default-model"
  config:
    provider: deepseek-official
    model: $MODEL_ID
EOF
log "配置完成"

# ---------- 5. 起隧道（429 退避重试） ----------
log "起 Cloudflare 隧道 ..."
pkill -x cloudflared 2>/dev/null; sleep 1
URL=""
for attempt in 1 2 3 4 5; do
  pkill -x cloudflared 2>/dev/null; sleep 1
  nohup cloudflared tunnel --url "http://127.0.0.1:8080" > /tmp/cloudflared-8080.log 2>&1 &
  for i in $(seq 1 20); do
    URL=$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' /tmp/cloudflared-8080.log 2>/dev/null | head -1)
    [ -n "$URL" ] && break
    sleep 1
  done
  [ -n "$URL" ] && break
  log "  第${attempt}次 429，退避重试 ..."
  pkill -x cloudflared 2>/dev/null
  sleep 8
done
log "隧道: ${URL:-失败}"
[ -n "$URL" ] && echo "$URL" > /tmp/chat-url.txt

# ---------- 6. 起 web ----------
log "起 dsh web ..."
pkill -f 'bin.js web' 2>/dev/null || true
sleep 2
fuser -k 8080/tcp 2>/dev/null || true
sleep 2
HOST="${URL#https://}"
DEEPSEEK_API_KEY="$API_KEY" nohup dsh web --host 127.0.0.1 --port 8080 --no-open \
  --public-url "$URL/" --trusted-host "$HOST" > /tmp/dsh-web.log 2>&1 &
sleep 15
TOKEN=$(grep -oE 'token=[A-Za-z0-9_-]+' /tmp/dsh-web.log 2>/dev/null | head -1 | cut -d= -f2)

# ---------- 7. 输出 ----------
echo ""
echo "=============================================="
if [ -n "$URL" ] && [ -n "$TOKEN" ]; then
  echo "✅ 恢复完成，聊天链接："
  echo ""
  echo "   ${URL}/?token=${TOKEN}"
  echo ""
else
  echo "⚠️ 未拿到完整链接，检查日志：/tmp/dsh-web.log"
  tail -20 /tmp/dsh-web.log
fi
echo "=============================================="
