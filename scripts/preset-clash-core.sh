#!/bin/bash
# 预置 OpenClash 内核
# 说明：vernesong/OpenClash 的 core 分支已移除 master/dev 与 premium 内核，
# 目前只保留 master/meta、master/smart、dev/meta、dev/smart。
# 下载失败只发警告并删除空文件，不产生 curl 404 / gzip / wget missing URL 之类的噪音，也不中断编译。

set -u
ARCH="${1:-amd64}"
CORE_DIR="files/etc/openclash/core"
BASE="https://raw.githubusercontent.com/vernesong/OpenClash/core"
mkdir -p "$CORE_DIR"

fetch_core() {
    local url="$1" out="$2" tmp
    tmp="${out}.tar.gz"
    if wget -q --timeout=30 --tries=2 -O "$tmp" "$url" && tar -xzOf "$tmp" > "$out" 2>/dev/null && [ -s "$out" ]; then
        chmod +x "$out"
        echo "已预置内核: $out"
    else
        rm -f "$out" "$tmp"
        echo "::warning::内核下载失败，已跳过: $url"
    fi
    rm -f "$tmp"
}

fetch_data() {
    local url="$1" out="$2"
    if wget -q --timeout=30 --tries=2 -O "$out" "$url" && [ -s "$out" ]; then
        echo "已预置数据: $out"
    else
        rm -f "$out"
        echo "::warning::数据下载失败，已跳过: $url"
    fi
}

fetch_core "$BASE/dev/meta/clash-linux-${ARCH}.tar.gz"    "$CORE_DIR/clash"
fetch_core "$BASE/master/meta/clash-linux-${ARCH}.tar.gz" "$CORE_DIR/clash_meta"
# TUN(Premium) 内核上游已停止发布，不再生成空的 clash_tun

fetch_data "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"   "files/etc/openclash/GeoIP.dat"
fetch_data "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat" "files/etc/openclash/GeoSite.dat"

chmod +x "$CORE_DIR"/clash* 2>/dev/null || true
