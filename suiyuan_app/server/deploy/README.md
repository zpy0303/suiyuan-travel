# 后端部署说明

## 线上环境

| 项 | 值 |
| --- | --- |
| 服务器 | 阿里云 ECS `i-bp12ikkgeq4yl6qhrze3`（cn-hangzhou） |
| 公网 IP | `121.40.180.53` |
| 系统 | Alibaba Cloud Linux 3（Anolis，兼容 RHEL 8 / dnf） |
| 规格 | 1 vCPU / 1.8 GB 内存 / 40 GB 磁盘（已有 2 GB swap） |
| Node | v25.5.0（`/usr/bin/node` → `/usr/local/node/bin/node`） |
| 代码目录 | `/opt/suiyuan-api` |
| 进程管理 | systemd 单元 `suiyuan-api` |
| 监听端口 | `8080`（`0.0.0.0`） |
| MySQL | Docker 容器 `slate-mysql`，宿主 `3307` → 容器 `3306` |
| Redis | Docker 容器 `redis`，宿主 `6380` → 容器 `6379` |
| 日志 | `journalctl -u suiyuan-api` |

服务端用回环地址连数据库（`.env` 里 `DB_HOST=127.0.0.1`），不绕公网。

## 部署 / 更新

在 Mac 本地执行（依赖 root 公钥已写入服务器 `authorized_keys`）：

```bash
cd suiyuan_app/server

./deploy/deploy.sh                 # 全量：上传 + npm install + 重启 + 健康检查
./deploy/deploy.sh --skip-install  # 只更新代码（改了 src/ 而没动依赖时用这个）
```

脚本做的事：打包（排除 `node_modules`、`.env`）→ 上传 `/tmp` → 远端备份旧版本到 `/root/suiyuan-api-backup-*.tar.gz` → 解包到 `/opt/suiyuan-api` → 首次部署时用 `deploy/env.production` 生成 `.env`（已存在则保留，不覆盖线上密钥）→ 安装生产依赖（走 npmmirror）→ 重装 systemd 单元并 `restart` → 轮询 `/api/health` → 检查公网可达性。

## 常用运维

```bash
# 状态 / 启动 / 停止 / 重启
systemctl status suiyuan-api
systemctl restart suiyuan-api

# 实时日志（Ctrl+C 退出）
journalctl -u suiyuan-api -f
journalctl -u suiyuan-api -n 100 --no-pager   # 最近 100 行

# 健康检查
curl -s http://127.0.0.1:8080/api/health

# 冒烟测试（50 项，会先清理限流计数）
cd /opt/suiyuan-api && API_BASE=http://127.0.0.1:8080 node scripts/smoke-test.js

# 改配置：编辑 /opt/suiyuan-api/.env 后重启
vi /opt/suiyuan-api/.env && systemctl restart suiyuan-api

# 回滚到上一个版本
ls /root/suiyuan-api-backup-*.tar.gz
tar -xzf /root/suiyuan-api-backup-<时间戳>.tar.gz -C /opt/suiyuan-api
systemctl restart suiyuan-api
```

## 环境变量

见 `deploy/env.production`。要点：

- `PORT=8080`
- `JWT_SECRET` 必须换成强随机值，泄露等于任何人可伪造登录态
- `DB_HOST` / `REDIS_HOST` 用 `127.0.0.1`（同机 Docker 映射端口）
- 打卡围栏 `FENCE_METERS=200`，与客户端 `AppConfig.checkinFenceMeters` 必须一致

## 安全组（必须放行才能公网访问）

阿里云 ECS 默认只放行少数端口，本机 `iptables` 全放行、`firewalld` 未启用，**公网不通一律先查安全组**。

需要放行入方向：TCP `8080`，授权对象 `0.0.0.0/0`（或限定客户端出口 IP 段）。

控制台路径：ECS → 实例 → 安全组 → 配置规则 → 入方向 → 手动添加。

## 待办的安全加固

1. **`3307` / `6380` 目前对公网开放**，且 MySQL `root@%`、Redis 密码都较弱。生产上应改为：安全组只放行 VPC 内网，或关闭端口映射改为容器网络互通（后端与容器同机，可直接用容器 IP / `host` 网络）。
2. **HTTP 明文 + IP 直连**：正式发布前应加域名 + HTTPS（Nginx/Caddy 反代 8080），然后删掉 `Info.plist` 里的 `NSAllowsArbitraryLoads`。
3. 关闭 root 密码登录，改用密钥（公钥已配置，可直接 `PasswordAuthentication no`）。
