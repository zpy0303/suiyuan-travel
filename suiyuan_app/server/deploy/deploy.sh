#!/usr/bin/env bash
# 随缘旅行后端一键部署（Mac 本地执行 -> 阿里云 121.40.180.53）
#
# 用法：
#   ./deploy/deploy.sh                # 全量部署（上传 + 装依赖 + 重启）
#   ./deploy/deploy.sh --skip-install # 只更新代码，不跑 npm install
#   DEPLOY_HOST=1.2.3.4 ./deploy/deploy.sh
#
# 前置：本机公钥已写入服务器 root 的 authorized_keys（免密登录）
set -euo pipefail

HOST="${DEPLOY_HOST:-121.40.180.53}"
REMOTE_DIR="/opt/suiyuan-api"
SERVER_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TS="$(date +%Y%m%d-%H%M%S)"
PKG_NAME="suiyuan-api-${TS}.tar.gz"
SKIP_INSTALL=""
[ "${1:-}" = "--skip-install" ] && SKIP_INSTALL="1"

SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=12 -o StrictHostKeyChecking=accept-new)

echo "==> 1/6 本地打包（排除 node_modules / .env / 日志）"
tar -czf "/tmp/${PKG_NAME}" -C "${SERVER_DIR}" \
  --exclude node_modules --exclude .env --exclude '*.log' --exclude .DS_Store .
echo "    包大小: $(ls -lh /tmp/${PKG_NAME} | awk '{print $5}')"

echo "==> 2/6 上传到 ${HOST}:/tmp/"
scp "${SSH_OPTS[@]}" "/tmp/${PKG_NAME}" "root@${HOST}:/tmp/${PKG_NAME}"
# 本地 .env 含真实密钥、不进 Git，只在首次部署时单独传上去
if [ -f "${SERVER_DIR}/.env" ]; then
  scp "${SSH_OPTS[@]}" "${SERVER_DIR}/.env" "root@${HOST}:/tmp/suiyuan-api.env"
  echo "    已上传本地 .env（仅用于首次初始化远端配置）"
fi

echo "==> 3/6 远端解包 + 安装依赖 + 注册 systemd"
ssh "${SSH_OPTS[@]}" "root@${HOST}" bash -s <<REMOTE
set -euo pipefail
REMOTE_DIR="${REMOTE_DIR}"
PKG="/tmp/${PKG_NAME}"
SKIP_INSTALL="${SKIP_INSTALL}"

mkdir -p "\${REMOTE_DIR}"

# 备份旧版本（不含 .env，部署包本身也不含）
if [ -f "\${REMOTE_DIR}/package.json" ]; then
  BK="/root/suiyuan-api-backup-\$(date +%Y%m%d-%H%M%S).tar.gz"
  tar -czf "\${BK}" -C "\${REMOTE_DIR}" --exclude=.env --exclude=node_modules . 2>/dev/null || true
  echo "    已备份旧版本 -> \${BK}"
fi

tar -xzf "\${PKG}" -C "\${REMOTE_DIR}"
echo "    代码已更新到 \${REMOTE_DIR}"

# 首次部署生成 .env（已有则保留，不覆盖线上密钥）
# 仓库里的 env.production 只有占位符，真实值来自本地 server/.env
if [ ! -f "\${REMOTE_DIR}/.env" ]; then
  if [ -f /tmp/suiyuan-api.env ]; then
    mv /tmp/suiyuan-api.env "\${REMOTE_DIR}/.env"
    chmod 600 "\${REMOTE_DIR}/.env"
    echo "    已用本地 server/.env 初始化远端配置（首次）"
  else
    cp "\${REMOTE_DIR}/deploy/env.production" "\${REMOTE_DIR}/.env"
    chmod 600 "\${REMOTE_DIR}/.env"
    echo "    ⚠️  本地没有 server/.env，已生成占位模板"
    echo "    ⚠️  请编辑 \${REMOTE_DIR}/.env 填入真实 DB_PASSWORD / JWT_SECRET 后重启"
  fi
else
  echo "    .env 已存在，保留原配置"
fi
rm -f /tmp/suiyuan-api.env

if [ -z "\${SKIP_INSTALL}" ]; then
  echo "    安装生产依赖..."
  cd "\${REMOTE_DIR}"
  npm install --omit=dev --no-audit --no-fund --loglevel=error \
    --registry=https://registry.npmmirror.com
fi

install -m 644 "\${REMOTE_DIR}/deploy/suiyuan-api.service" /etc/systemd/system/suiyuan-api.service
systemctl daemon-reload
systemctl enable suiyuan-api >/dev/null 2>&1 || true
systemctl restart suiyuan-api
rm -f "\${PKG}"
REMOTE

echo "==> 4/6 等待服务就绪"
for i in $(seq 1 20); do
  if ssh "${SSH_OPTS[@]}" "root@${HOST}" 'curl -fsS -m 3 http://127.0.0.1:8080/api/health >/dev/null 2>&1'; then
    break
  fi
  sleep 1
  [ "$i" = 20 ] && { echo "!! 服务未在 20s 内就绪，查看日志："; ssh "${SSH_OPTS[@]}" "root@${HOST}" 'journalctl -u suiyuan-api -n 40 --no-pager'; exit 1; }
done

echo "==> 5/6 健康检查（本机）"
ssh "${SSH_OPTS[@]}" "root@${HOST}" 'echo -n "    /api/health -> "; curl -fsS -m 5 http://127.0.0.1:8080/api/health; echo; systemctl is-active suiyuan-api | sed "s/^/    systemd: /"; ss -lntp | grep ":8080 " | sed "s/^/    /"'

echo "==> 6/6 公网可达性"
if curl -fsS -m 8 "http://${HOST}:8080/api/health" >/dev/null 2>&1; then
  echo "    ✅ 公网 http://${HOST}:8080 可访问"
else
  echo "    ⚠️  公网 8080 不可达：请到阿里云控制台「安全组」放行入方向 TCP 8080"
fi

rm -f "/tmp/${PKG_NAME}"
echo "==> 部署完成"
