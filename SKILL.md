---
name: dsh-web-chat
description: 一键搭建 DeepSeek Harness (dsh) 的网页聊天界面，并通过 Cloudflare 隧道映射到公网，输出一个可直接在浏览器打开的聊天链接。当用户想要「起一个 dsh web 聊天」「把 dsh 网页版暴露到公网」「生成公网聊天链接」「链接断了要重来/恢复」或环境重置后需要重建 dsh web 聊天服务时使用此技能。适合临时/共享一个带 token 的公开聊天入口。
---

# dsh-web-chat 公网聊天

把 dsh（DeepSeek Harness，`@deepseek-ai/dsh`）的 web 聊天界面一键部署到公网，输出带 token 的聊天链接。

## 何时使用

- 用户要求「启动 dsh web 聊天」「给我公网聊天链接」
- 之前的链接失效、环境重置，用户说「重来」「链接挂了」
- 需要临时共享一个网页版 AI 聊天入口

## 核心流程（务必按此顺序执行）

1. **清理旧进程**：用 `pkill -x cloudflared` 和 `pkill -x dsh`（精确进程名）。
2. **装依赖**（见下方「依赖安装」）。
3. **起隧道**：`cloudflared tunnel --url http://127.0.0.1:8080`，从日志 grep `*.trycloudflare.com`。
4. **起 web**：`dsh web --host 127.0.0.1 --port 8080 --no-open --public-url "<URL>/" --trusted-host "<HOST>"`，从日志 grep `token=`。
5. **输出链接**：`<URL>/?token=<token>`。

## 依赖安装要点

| 依赖 | 说明 |
|------|------|
| node24 | 从 `https://nodejs.org/dist/v24.6.0/node-v24.6.0-linux-x64.tar.xz` 下载，解压到 `/opt/node24`，删掉 include/share/npm 精简。dsh 的 napi 插件要求 node>=24 |
| cloudflared | GitHub 官方源下载，失败走镜像 `https://gh-proxy.com/https://github.com/...`（ghfast.top、ghproxy.net 备用） |
| dsh | `pnpm add -g @deepseek-ai/dsh`，然后建 wrapper：`exec /opt/node24/bin/node "<dsh 的 bin.js>" "$@"`。需 `pnpm config set allow-build-scripts true` 批准原生模块构建 |

## 已知坑（务必规避）

1. **`pkill -f cloudflared` 会误杀脚本自身** —— 必须用 `pkill -x cloudflared`。
2. **cloudflared 快速隧道会 429 限流**（太频繁创建）—— 脚本内已带退避重试（最多 5 次，每次间隔 8 秒）。
3. **环境会不定期重置** —— /opt/node24、dsh、cloudflared 会被清空，需重建。脚本已做成幂等：依赖存在就跳过下载。
4. **`/etc/profile` 的 `$(id -u)` 在空 PATH 下报错** —— 脚本开头显式 export PATH。

## 执行方式

直接运行捆绑脚本，一条命令完成全部：

```bash
bash scripts/start-chat.sh
```

脚本幂等：依赖已装则跳过，进程重复则先清理。环境重置后重跑即可恢复。

## 输出与安全

- 脚本最终打印形如 `https://xxx.trycloudflare.com/?token=xxx` 的完整链接。
- **token 就是访问钥匙，务必提醒用户不要外发。**
- 隧道是临时的（`*.trycloudflare.com`），容器/环境重启后地址会变，重跑脚本拿新链接即可。
