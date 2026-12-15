#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST_FILE="${MANIFEST_FILE:-${ROOT_DIR}/lzc-manifest.yml}"
ARCH="${ARCH:-amd64}"

log() {
  printf '[lzc-sync] %s\n' "$*" >&2
}

copy_to_lazycat() {
  local image="$1"
  local output

  log "syncing ${image} to lazycat registry (${ARCH})"
  output="$(lzc-cli appstore copy-image "${image}" --arch "${ARCH}")"
  printf '%s\n' "${output}" >&2
  printf '%s\n' "${output}" | awk '/uploaded:/ { print $2 }' | tail -n 1
}

replace_image() {
  local old="$1"
  local new="$2"
  local file="$3"

  node -e '
    const fs = require("fs");
    const [oldValue, newValue, file] = process.argv.slice(1);
    const content = fs.readFileSync(file, "utf8");
    fs.writeFileSync(file, content.split(oldValue).join(newValue));
  ' "${old}" "${new}" "${file}"
}

sync_and_replace() {
  local source_image="$1"
  local target_image

  # 已同步过的镜像在 manifest 里是 registry.lazycat.cloud 的摘要地址，不再是上游 tag。
  # 这种条目不需要重新搬运（避免每次升级都把 mongo/minio 等大镜像重拷一遍），
  # 只有刚改过 tag、manifest 还写着上游地址的条目才会真正同步。
  if ! grep -qF "${source_image}" "${MANIFEST_FILE}"; then
    log "skip ${source_image} (manifest 已指向懒猫摘要地址)"
    return 0
  fi

  target_image="$(copy_to_lazycat "${source_image}")"
  if [ -z "${target_image}" ]; then
    log "failed to parse lazycat image URL for ${source_image}"
    exit 1
  fi

  replace_image "${source_image}" "${target_image}" "${MANIFEST_FILE}"
}

cd "${ROOT_DIR}"

sync_and_replace "registry.cn-hangzhou.aliyuncs.com/fastgpt/pgvector:0.8.0-pg15"
sync_and_replace "registry.cn-hangzhou.aliyuncs.com/fastgpt/mongo:5.0.32"
sync_and_replace "registry.cn-hangzhou.aliyuncs.com/fastgpt/redis:7.2-alpine"
sync_and_replace "registry.cn-hangzhou.aliyuncs.com/fastgpt/minio:RELEASE.2025-09-07T16-13-09Z"
sync_and_replace "registry.cn-hangzhou.aliyuncs.com/fastgpt/fastgpt-code-sandbox:v5.0.2"
sync_and_replace "registry.cn-hangzhou.aliyuncs.com/fastgpt/fastgpt-plugin:v1.3.0"
sync_and_replace "registry.cn-hangzhou.aliyuncs.com/labring/aiproxy:v0.8.1"
# 主应用使用本地构建镜像（见 sync-release-images.sh），不在此处同步官方 fastgpt 镜像。

log "updated ${MANIFEST_FILE}"
log "now run: lzc-cli project release -o release/fastgpt.lpk"
