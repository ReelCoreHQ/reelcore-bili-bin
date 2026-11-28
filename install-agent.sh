#!/bin/sh
# 境外 agent 一键安装（不用 Docker —— 容器化会让落盘路径和磁盘判断失真）
#
# 两种取二进制的方式：
#   1) GitHub Release（带只读 token）：GH_TOKEN=xxx sh install-agent.sh
#   2) 国内 web 分发（无需 token）：WEB_BASE=http://你的地址:8787 sh install-agent.sh
#
# 其余参数：
#   PORT=18899        监听端口
#   MAX_FREE_GB=10    磁盘水位
#   ROOT=auto         落盘根，auto=自动选最大盘
#   SHOTS=3           截图张数
#   GROUP/PROVIDER    制作组 / 分发方
#   GH_TAG=latest     指定版本，如 v1.1.0
set -e

# 默认从公开二进制仓库下载：无需任何 token
BIN_OWNER="${BIN_OWNER:-ReelCoreHQ}"
BIN_REPO="${BIN_REPO:-reelcore-bili-bin}"
BIN_TAG="${BIN_TAG:-latest}"
GH_OWNER="${GH_OWNER:-ReelCoreHQ}"
GH_REPO="${GH_REPO:-reelcore-bili}"
GH_TAG="${GH_TAG:-latest}"
GH_TOKEN="${GH_TOKEN:-}"
BILI_TOKEN="${BILI_TOKEN:-}"
CODE=""
RELAY=""
# 解析 --code/--relay（也能用环境变量）
while [ $# -gt 0 ]; do
  case "$1" in
    --code) CODE="$2"; shift 2 ;;
    --relay) RELAY="$2"; shift 2 ;;
    --code=*) CODE="${1#*=}"; shift ;;
    --relay=*) RELAY="${1#*=}"; shift ;;
    *) shift ;;
  esac
done
[ -n "$CODE" ] && CODE="${BILI_CODE:-$CODE}"
[ -n "$RELAY" ] && RELAY="${BILI_RELAY:-$RELAY}"
WEB_BASE="${WEB_BASE:-}"
PORT="${PORT:-18899}"
MAX_FREE_GB="${MAX_FREE_GB:-10}"
ROOT="${ROOT:-auto}"
SHOTS="${SHOTS:-3}"
TOKEN_TTL="${TOKEN_TTL:-90}"   # 分钟；控制端每 5 分钟续期，失联后 90 分钟自我锁定
GROUP="${GROUP:-COLAWEB}"
PROVIDER="${PROVIDER:-BILI}"

ARCH=$(uname -m)
case "$ARCH" in
  x86_64|amd64) BIN=bili-linux-amd64 ;;
  aarch64|arm64) BIN=bili-linux-arm64 ;;
  *) echo "不支持的架构: $ARCH"; exit 1 ;;
esac

download_bin() {
  # ① 公开二进制仓库（默认，无需 token）
  if [ -n "$BIN_REPO" ]; then
    echo "    来源: $BIN_OWNER/$BIN_REPO @ $BIN_TAG（公开，无需 token）" >&2
    if [ "$BIN_TAG" = "latest" ]; then
      URL="https://github.com/$BIN_OWNER/$BIN_REPO/releases/latest/download/$BIN"
    else
      URL="https://github.com/$BIN_OWNER/$BIN_REPO/releases/download/$BIN_TAG/$BIN"
    fi
    if curl -fsSL --max-time 300 "$URL" -o /usr/local/bin/bili.new 2>/dev/null; then
      return 0
    fi
    echo "    [!] 公开仓库下载失败" >&2
  fi
  # ② 私有源码仓库（带 token，供内部测试）
  if [ -n "$GH_TOKEN" ]; then
    echo "    来源: 私有仓库 $GH_OWNER/$GH_REPO @ $GH_TAG" >&2
    API="https://api.github.com/repos/$GH_OWNER/$GH_REPO/releases"
    if [ "$GH_TAG" = "latest" ]; then RELURL="$API/latest"; else RELURL="$API/tags/$GH_TAG"; fi
    REL=$(curl -fsSL -H "Authorization: token $GH_TOKEN" --max-time 30 "$RELURL" 2>/dev/null || true)
    ID=""
    if command -v python3 >/dev/null 2>&1 && [ -n "$REL" ]; then
      ID=$(printf '%s' "$REL" | python3 -c "
import json,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit(0)
for a in d.get('assets') or []:
    if a.get('name')=='$BIN':
        print(a['id']); break
" 2>/dev/null)
    fi
    if [ -n "$ID" ]; then
      curl -fsSL --location-trusted -H "Authorization: token $GH_TOKEN" \
        -H "Accept: application/octet-stream" --max-time 300 \
        "$API/assets/$ID" -o /usr/local/bin/bili.new 2>/dev/null && return 0
    fi
    echo "    [!] 私有仓库下载失败" >&2
  fi
  # ③ 国内 web 分发
  if [ -n "$WEB_BASE" ]; then
    echo "    来源: $WEB_BASE" >&2
    curl -fsSL --max-time 300 "$WEB_BASE/api/bili-bin" -o /usr/local/bin/bili.new && return 0
  fi
  return 1
}

echo "==> 1/6 检查环境"
[ "$(id -u)" = "0" ] || { echo "需要 root 运行"; exit 1; }
echo "    $(uname -s) $ARCH"

echo "==> 2/6 安装依赖（ffmpeg / mediainfo / curl）"
if command -v apt-get >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq >/dev/null 2>&1 || true
  apt-get install -y --no-install-recommends ffmpeg mediainfo curl ca-certificates >/dev/null 2>&1 || true
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y ffmpeg mediainfo curl >/dev/null 2>&1 || dnf install -y ffmpeg-free mediainfo curl >/dev/null 2>&1 || true
elif command -v yum >/dev/null 2>&1; then
  yum install -y ffmpeg mediainfo curl >/dev/null 2>&1 || true
elif command -v apk >/dev/null 2>&1; then
  apk add --no-cache ffmpeg mediainfo curl ca-certificates >/dev/null 2>&1 || true
fi
command -v ffmpeg >/dev/null 2>&1 && echo "    ffmpeg ok" || echo "    [!] ffmpeg 缺失，无法合并音视频"
command -v mediainfo >/dev/null 2>&1 && echo "    mediainfo ok" || echo "    [!] mediainfo 缺失"

echo "==> 3/6 下载 bili 二进制"
if ! download_bin; then
  echo "下载失败：公开仓库不可达，可设 WEB_BASE（国内分发）或 GH_TOKEN（私有仓库）"
  exit 1
fi
chmod +x /usr/local/bin/bili.new
# 升级场景下旧进程占用着二进制，必须先停，否则 mv 报 Text file busy
systemctl stop bili-agent 2>/dev/null || true
sleep 1
mv /usr/local/bin/bili.new /usr/local/bin/bili
/usr/local/bin/bili version | sed 's/^/    /'

echo "==> 4/6 生成 token"
mkdir -p /etc/bili
if [ -n "$BILI_TOKEN" ]; then
  TOKEN="$BILI_TOKEN"
elif [ -s /etc/bili/agent.env ]; then
  TOKEN=$(grep BILI_TOKEN /etc/bili/agent.env | cut -d= -f2)
  echo "    沿用已有 token"
else
  TOKEN=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 32)
fi
cat > /etc/bili/agent.env <<ENVEOF
BILI_TOKEN=$TOKEN
ENVEOF
chmod 600 /etc/bili/agent.env
echo "    token: $TOKEN"

echo "==> 5/6 写 systemd 服务"
cat > /etc/systemd/system/bili-agent.service <<SVCEOF
[Unit]
Description=bili agent — 境外下载端
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=/etc/bili/agent.env
ExecStart=/usr/local/bin/bili agent -addr 0.0.0.0:$PORT -root $ROOT -token-env BILI_TOKEN -max-free-gb $MAX_FREE_GB -shots $SHOTS -group $GROUP -provider $PROVIDER -token-ttl $TOKEN_TTL
Restart=always
RestartSec=5
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
SVCEOF
systemctl daemon-reload
systemctl enable bili-agent >/dev/null 2>&1
systemctl restart bili-agent
sleep 3
systemctl is-active bili-agent | sed 's/^/    服务: /'

echo "==> 6/6 注册到控制端"
IP4=$(curl -4 -fsS --max-time 6 https://api.ipify.org 2>/dev/null || true)
IP6=$(curl -6 -fsS --max-time 6 https://ipv6.icanhazip.com 2>/dev/null | tr -d '\n' || true)
IP="$IP4"; [ -z "$IP" ] && IP="$IP6"
echo "    公网: ${IP:-未知}"

REG_OK=0
if [ -n "$CODE" ] && [ -n "$RELAY" ] && [ -n "$IP" ]; then
  echo "    用安装码向 $RELAY 注册…"
  RESP=$(curl -fsS --max-time 20 -X POST "$RELAY/api/agents/register" \
    -H 'Content-Type: application/json' \
    -d "{\"code\":\"$CODE\",\"url\":\"http://$IP:$PORT\",\"token\":\"$TOKEN\",\"hostname\":\"$(hostname)\"}" 2>/dev/null || true)
  case "$RESP" in
    *'"ok":true'*) REG_OK=1; echo "    ✓ 已注册：$RESP" ;;
    *) echo "    [!] 注册返回：${RESP:-无响应}" ;;
  esac
fi
if [ "$REG_OK" = "0" ]; then
  [ -z "$CODE" ] && echo "    （未提供安装码，跳过自动注册）"
  echo "    手动添加：地址 http://$IP:$PORT  Token $TOKEN"
fi

echo
echo "完成。"
echo "  地址  : http://${IP:-<公网IP>}:$PORT"
echo "  Token : $TOKEN"
echo "  落盘  : $(/usr/local/bin/bili agent -root auto -addr 127.0.0.1:1 -token x 2>&1 | grep 自动选盘 | head -1 || echo '启动后看 journalctl')"
echo
curl -s -H "Authorization: Bearer $TOKEN" "http://127.0.0.1:$PORT/api/health" || echo "  (启动中，稍后 systemctl status bili-agent)"
echo
