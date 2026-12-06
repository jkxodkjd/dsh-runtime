# dsh-runtime

dsh web 公网聊天的一键恢复仓库。用于在沙箱环境重置后，快速恢复依赖（node24 / cloudflared）并重新拉起 dsh web 公网聊天。

## 内容

- `scripts/start-chat.sh` — 核心一键自愈脚本（装依赖→起隧道→起 web→输出链接）
- `bin/node24.tar.gz` — Node.js v24.6.0（dsh 的 napi 插件要求 node>=24）
- `bin/cloudflared.tar.gz` — Cloudflare 隧道客户端
- `restore.sh` — 恢复入口：解压二进制 + 调 start-chat.sh
- `SKILL.md` — 技能文档

## 使用

```bash
git clone https://github.com/jkxodkjd/dsh-runtime.git
cd dsh-runtime
bash restore.sh
```

`restore.sh` 会：解压 node24 到 `/opt`、cloudflared 到 `/usr/local/bin`，然后调用 `scripts/start-chat.sh` 完成 dsh 安装与公网链路搭建，最后输出带 token 的聊天链接。
