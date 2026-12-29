#!/usr/bin/env bash
set -euo pipefail

TOKEN=""
DEVICE_NAME=""

usage() {
    cat <<EOF
用法:
  $0 -t <TOKEN> [-n <DEVICE_NAME>]
  $0 <TOKEN> [DEVICE_NAME]

参数:
  -t, --token <TOKEN>              TraffMonetizer Token（必填）
  -n, --device-name <DEVICE_NAME>  设备名称（可选，默认使用当前主机名）
  -h, --help                       显示帮助信息
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--token)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "错误: $1 缺少参数值" >&2
                exit 1
            fi
            TOKEN="$2"
            shift 2
            ;;
        -n|--device-name)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "错误: $1 缺少参数值" >&2
                exit 1
            fi
            DEVICE_NAME="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "错误: 未知参数 $1" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [[ -z "$TOKEN" ]]; then
                TOKEN="$1"
            elif [[ -z "$DEVICE_NAME" ]]; then
                DEVICE_NAME="$1"
            else
                echo "错误: 多余的参数 $1" >&2
                usage >&2
                exit 1
            fi
            shift
            ;;
    esac
done

# 校验必填参数 TOKEN
if [[ -z "$TOKEN" ]]; then
    echo "错误: 必须指定 TOKEN" >&2
    usage >&2
    exit 1
fi

# 未指定 DEVICE_NAME 时使用默认主机名
if [[ -z "$DEVICE_NAME" ]]; then
    DEVICE_NAME="$(hostname)"
fi

# 自动判断 CPU 架构
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64|amd64)
        IMAGE="traffmonetizer/cli_v2"
        ;;
    aarch64|arm64)
        IMAGE="traffmonetizer/cli_v2:arm64v8"
        ;;
    armv7l|armhf)
        IMAGE="traffmonetizer/cli_v2:arm32v7"
        ;;
    *)
        echo "错误: 不支持的 CPU 架构: $ARCH" >&2
        exit 1
        ;;
esac

echo "架构: $ARCH"
echo "镜像: $IMAGE"
echo "设备名: $DEVICE_NAME"

# 如果已存在名为 tm 的容器则先移除
docker rm -f tm >/dev/null 2>&1 || true

# 部署 tm 容器
if docker run --restart=always -d --name tm "$IMAGE" \
    start accept --token "$TOKEN" --device-name "$DEVICE_NAME"; then
    echo "tm 容器部署成功，开始部署 watchtower..."

    # 如果已存在名为 watchtower 的容器则先移除
    docker rm -f watchtower >/dev/null 2>&1 || true

    docker run --restart=unless-stopped -d --name watchtower \
        -v /var/run/docker.sock:/var/run/docker.sock \
        nickfedor/watchtower --cleanup --interval 43200 tm

    echo "watchtower 容器部署成功！"
else
    echo "错误: tm 容器部署失败，跳过 watchtower 部署" >&2
    exit 1
fi
