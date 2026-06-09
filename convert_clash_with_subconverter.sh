#!/bin/bash

# macOS helper for converting a local Clash YAML file into other common formats
# by using tindy2013/subconverter in offline generate mode.
#
# Usage examples:
#   ./convert_clash_with_subconverter.sh \
#     --input /path/to/clash.yaml \
#     --output /path/to/output.conf \
#     --target surge4
#
#   ./convert_clash_with_subconverter.sh \
#     -i /path/to/clash.yaml \
#     -o /path/to/output.txt \
#     -t quanx \
#     --mode list
#
# Parameters:
#   --input   / -i   Source Clash YAML file path.
#   --output  / -o   Destination file path.
#   --target  / -t   Target format. Examples: clash, quanx, loon, ss, v2ray,
#                    surge2, surge3, surge4.
#   --mode          full|list. "full" exports a standalone config generated from
#                    subconverter's built-in template. "list" exports node list
#                    style output for the target client.
#   --list-targets  Print supported targets.
#   --force-update  Re-download subconverter runtime.
#   --help   / -h   Show help.

set -u
set -o pipefail

SCRIPT_NAME="$(basename "$0")"
DEFAULT_MODE="full"
INSTALL_ROOT="$HOME/Library/Application Support/subconverter-cli"
RUNTIME_CACHE_DIR="$INSTALL_ROOT/runtime"
FORCE_UPDATE=0
MODE="$DEFAULT_MODE"
INPUT_PATH=""
OUTPUT_PATH=""
RAW_TARGET=""
TARGET=""
TARGET_VER=""

log() {
  printf '[INFO] %s\n' "$*" >&2
}

warn() {
  printf '[WARN] %s\n' "$*" >&2
}

fail() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<EOF
Usage:
  $SCRIPT_NAME --input <clash.yaml> --output <target-file> --target <format> [--mode full|list]

Required:
  -i, --input           Input Clash YAML file path
  -o, --output          Output file path
  -t, --target          Target format

Optional:
      --mode            Export mode: full (default) or list
      --list-targets    Print supported target values
      --force-update    Re-download subconverter runtime
  -h, --help            Show this help

Examples:
  $SCRIPT_NAME -i ~/Downloads/clash.yaml -o ~/Desktop/surge.conf -t surge4
  $SCRIPT_NAME -i ~/Downloads/clash.yaml -o ~/Desktop/quanx.txt -t quanx --mode list

Notes:
  1. The script auto-downloads the proper macOS subconverter release on first run.
  2. "full" mode generates a standalone target config using subconverter's built-in template.
  3. "list" mode exports node list style output, which is often better for import-only workflows.
EOF
}

list_targets() {
  cat <<'EOF'
Supported targets:
  clash
  clashr
  quan
  quanx
  loon
  mellow
  ss
  sssub
  ssd
  ssr
  surfboard
  trojan
  v2ray
  mixed
  auto
  surge2      (alias of surge&ver=2)
  surge3      (alias of surge&ver=3)
  surge4      (alias of surge&ver=4)

You may also pass:
  surge&ver=2
  surge&ver=3
  surge&ver=4
EOF
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "缺少依赖命令: $1"
}

cleanup() {
  if [ -n "${WORK_DIR:-}" ] && [ -d "$WORK_DIR" ]; then
    rm -rf "$WORK_DIR"
  fi
  if [ -n "${DOWNLOAD_DIR:-}" ] && [ -d "$DOWNLOAD_DIR" ]; then
    rm -rf "$DOWNLOAD_DIR"
  fi
}

trap cleanup EXIT

normalize_target() {
  case "$1" in
    surge2|surge-2)
      TARGET="surge"
      TARGET_VER="2"
      ;;
    surge3|surge-3)
      TARGET="surge"
      TARGET_VER="3"
      ;;
    surge4|surge-4)
      TARGET="surge"
      TARGET_VER="4"
      ;;
    'surge&ver=2')
      TARGET="surge"
      TARGET_VER="2"
      ;;
    'surge&ver=3')
      TARGET="surge"
      TARGET_VER="3"
      ;;
    'surge&ver=4')
      TARGET="surge"
      TARGET_VER="4"
      ;;
    clash|clashr|quan|quanx|loon|mellow|ss|sssub|ssd|ssr|surfboard|trojan|v2ray|mixed|auto)
      TARGET="$1"
      TARGET_VER=""
      ;;
    *)
      fail "不支持的 target: $1。可先执行 '$SCRIPT_NAME --list-targets' 查看可用值。"
      ;;
  esac
}

absolute_file_path() {
  local input="$1"
  local parent
  local base

  parent="$(cd "$(dirname "$input")" && pwd)" || return 1
  base="$(basename "$input")"
  printf '%s/%s\n' "$parent" "$base"
}

detect_asset_name() {
  local arch
  arch="$(uname -m)"
  case "$arch" in
    arm64|aarch64)
      printf '%s\n' 'subconverter_darwinarm.tar.gz'
      ;;
    x86_64)
      printf '%s\n' 'subconverter_darwin64.tar.gz'
      ;;
    *)
      fail "当前 macOS 架构不受支持: $arch"
      ;;
  esac
}

install_runtime() {
  local asset_name
  local download_url
  local archive_path

  require_command curl
  require_command tar
  require_command mktemp
  require_command cp
  require_command awk

  asset_name="$(detect_asset_name)"
  download_url="https://github.com/tindy2013/subconverter/releases/latest/download/$asset_name"

  log "下载 subconverter 运行时: $asset_name"
  DOWNLOAD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/subconverter-install.XXXXXX")" || fail "无法创建临时下载目录"
  archive_path="$DOWNLOAD_DIR/$asset_name"

  curl -fL "$download_url" -o "$archive_path" >/dev/null 2>&1 || fail "下载 subconverter 失败: $download_url"
  tar -xzf "$archive_path" -C "$DOWNLOAD_DIR" || fail "解压 subconverter 失败"

  [ -x "$DOWNLOAD_DIR/subconverter/subconverter" ] || fail "解压后的 subconverter 二进制不存在"

  mkdir -p "$INSTALL_ROOT" || fail "无法创建运行时目录: $INSTALL_ROOT"
  rm -rf "$RUNTIME_CACHE_DIR"
  mv "$DOWNLOAD_DIR/subconverter" "$RUNTIME_CACHE_DIR" || fail "无法安装 subconverter 到: $RUNTIME_CACHE_DIR"
  chmod +x "$RUNTIME_CACHE_DIR/subconverter" || fail "无法设置 subconverter 可执行权限"
}

ensure_runtime() {
  if [ "$FORCE_UPDATE" -eq 1 ]; then
    rm -rf "$RUNTIME_CACHE_DIR"
  fi

  if [ -x "$RUNTIME_CACHE_DIR/subconverter" ] && { [ -f "$RUNTIME_CACHE_DIR/pref.toml" ] || [ -f "$RUNTIME_CACHE_DIR/pref.example.toml" ]; }; then
    return 0
  fi

  install_runtime
}

prepare_workdir() {
  require_command mktemp
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/subconverter-run.XXXXXX")" || fail "无法创建临时工作目录"
  mkdir -p "$WORK_DIR/runtime" || fail "无法创建运行目录"
  cp -R "$RUNTIME_CACHE_DIR/." "$WORK_DIR/runtime/" || fail "无法复制 subconverter 运行时"

  if [ ! -f "$WORK_DIR/runtime/pref.toml" ] && [ -f "$WORK_DIR/runtime/pref.example.toml" ]; then
    cp "$WORK_DIR/runtime/pref.example.toml" "$WORK_DIR/runtime/pref.toml" || fail "无法初始化 pref.toml"
  fi
}

patch_pref_for_full_mode() {
  local pref_file="$WORK_DIR/runtime/pref.toml"
  local tmp_file="$WORK_DIR/runtime/pref.toml.tmp"

  [ -f "$pref_file" ] || fail "pref.toml 不存在，无法生成 full 模式配置"

  awk '
    BEGIN {
      in_managed = 0
      in_rulesets = 0
    }
    /^\[managed_config\]/ {
      in_managed = 1
      in_rulesets = 0
      print
      next
    }
    /^\[rulesets\]/ {
      in_managed = 0
      in_rulesets = 1
      print
      next
    }
    /^\[/ {
      in_managed = 0
      in_rulesets = 0
      print
      next
    }
    {
      if (in_managed && $0 ~ /^write_managed_config = /) {
        print "write_managed_config = false"
        next
      }
      if (in_rulesets && $0 ~ /^enabled = /) {
        print "enabled = false"
        next
      }
      print
    }
  ' "$pref_file" > "$tmp_file" || fail "修改 pref.toml 失败"

  mv "$tmp_file" "$pref_file" || fail "替换 pref.toml 失败"
}

write_generate_ini() {
  local generate_file="$WORK_DIR/runtime/generate.ini"

  {
    printf '[cli_export]\n'
    printf 'path=%s\n' "$OUTPUT_PATH"
    printf 'target=%s\n' "$TARGET"
    if [ -n "$TARGET_VER" ]; then
      printf 'ver=%s\n' "$TARGET_VER"
    fi
    if [ "$MODE" = "list" ]; then
      printf 'list=true\n'
    fi
    printf 'url=%s\n' "$INPUT_PATH"
  } > "$generate_file" || fail "写入 generate.ini 失败"
}

run_conversion() {
  local log_file="$WORK_DIR/subconverter.log"

  (
    cd "$WORK_DIR/runtime" || exit 1
    ./subconverter -g --artifact cli_export >"$log_file" 2>&1
  )
  local exit_code=$?

  if [ $exit_code -ne 0 ]; then
    printf '\n' >&2
    sed -n '1,160p' "$log_file" >&2 2>/dev/null
    fail "subconverter 执行失败，退出码: $exit_code"
  fi

  if [ ! -s "$OUTPUT_PATH" ]; then
    printf '\n' >&2
    sed -n '1,160p' "$log_file" >&2 2>/dev/null
    fail "转换没有生成有效输出文件: $OUTPUT_PATH"
  fi

  if ! grep -q "generate SUCCESS" "$log_file"; then
    printf '\n' >&2
    sed -n '1,160p' "$log_file" >&2 2>/dev/null
    fail "subconverter 日志中未检测到成功标记，请检查输入文件是否为有效 Clash 配置"
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    -i|--input)
      [ $# -ge 2 ] || fail "--input 缺少参数"
      INPUT_PATH="$2"
      shift 2
      ;;
    -o|--output)
      [ $# -ge 2 ] || fail "--output 缺少参数"
      OUTPUT_PATH="$2"
      shift 2
      ;;
    -t|--target)
      [ $# -ge 2 ] || fail "--target 缺少参数"
      RAW_TARGET="$2"
      shift 2
      ;;
    --mode)
      [ $# -ge 2 ] || fail "--mode 缺少参数"
      MODE="$2"
      shift 2
      ;;
    --list-targets)
      list_targets
      exit 0
      ;;
    --force-update)
      FORCE_UPDATE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "未知参数: $1"
      ;;
  esac
done

[ -n "$INPUT_PATH" ] || fail "请通过 --input 指定 Clash YAML 文件路径"
[ -n "$OUTPUT_PATH" ] || fail "请通过 --output 指定输出文件路径"
[ -n "$RAW_TARGET" ] || fail "请通过 --target 指定目标格式"

case "$MODE" in
  full|list)
    ;;
  *)
    fail "--mode 仅支持 full 或 list"
    ;;
esac

[ -f "$INPUT_PATH" ] || fail "输入文件不存在: $INPUT_PATH"

mkdir -p "$(dirname "$OUTPUT_PATH")" || fail "无法创建输出目录: $(dirname "$OUTPUT_PATH")"

INPUT_PATH="$(absolute_file_path "$INPUT_PATH")" || fail "无法解析输入文件绝对路径"
OUTPUT_PATH="$(absolute_file_path "$OUTPUT_PATH")" || fail "无法解析输出文件绝对路径"
normalize_target "$RAW_TARGET"

ensure_runtime
prepare_workdir

if [ "$MODE" = "full" ]; then
  patch_pref_for_full_mode
fi

write_generate_ini
run_conversion

log "转换完成"
log "输入文件: $INPUT_PATH"
log "输出文件: $OUTPUT_PATH"
log "目标格式: ${TARGET}${TARGET_VER:+&ver=$TARGET_VER}"
log "导出模式: $MODE"
