#!/bin/bash
# ========================================
# 通用工具函数库
# 颜色、日志函数、常量定义
# ========================================

# 版本信息
RUIJIE_VERSION="4.0.0"
RUIJIE_BUILD_DATE="2026-09-13"
RUIJIE_API_SCHEMA_VERSION="2"

# 退出码常量
EXIT_NETWORK_UNREACHABLE=10
EXIT_AUTH_FAILED=11
EXIT_CONFIG_MISSING=12
EXIT_DAEMON_ALREADY_RUNNING=13
EXIT_PERMISSION_DENIED=14

# 调试模式（可通过 -v/--verbose 开启）
VERBOSE=false

# 颜色定义
export COLOR_RED='\033[0;31m'
export COLOR_GREEN='\033[0;32m'
export COLOR_YELLOW='\033[1;33m'
export COLOR_BLUE='\033[0;34m'
export COLOR_CYAN='\033[0;36m'
export COLOR_NC='\033[0m'

# 日志函数
log_info() {
    printf '%b\n' "${COLOR_BLUE}[INFO]${COLOR_NC} $1" >&2
}

log_success() {
    printf '%b\n' "${COLOR_GREEN}[OK]${COLOR_NC} $1" >&2
}

log_warning() {
    printf '%b\n' "${COLOR_YELLOW}[WARN]${COLOR_NC} $1" >&2
}

log_error() {
    printf '%b\n' "${COLOR_RED}[ERROR]${COLOR_NC} $1" >&2
}

log_step() {
    printf '%b\n' "${COLOR_CYAN}[STEP]${COLOR_NC} $1" >&2
}

USER_AGENT="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

# 默认配置路径
RUIJIE_CONFIG_HOME="${RUIJIE_CONFIG_HOME:-${HOME:-/root}/.config/ruijie}"
CONFIG_DIR="${CONFIG_DIR:-$RUIJIE_CONFIG_HOME}"
CONFIG_FILE="${CONFIG_FILE:-${CONFIG_DIR}/ruijie.conf}"
PORTAL_ORIGIN_FILE="${PORTAL_ORIGIN_FILE:-${CONFIG_DIR}/last_portal_origin}"
RUIJIE_DEFAULT_PORTAL_ORIGIN="${RUIJIE_DEFAULT_PORTAL_ORIGIN:-http://10.30.252.71}"
PIDFILE="${PIDFILE:-/var/run/ruijie-daemon.pid}"
LOGFILE="${LOGFILE:-/var/log/ruijie-daemon.log}"

# 配置文件权限修复
fix_config_perms() {
    if [ -f "$CONFIG_FILE" ]; then
        chmod 600 "$CONFIG_FILE" 2>/dev/null || true
    fi
}

# ========================================
# 代理相关常量和工具函数
# ========================================

# 默认不经过代理的目标（锐捷认证必须直连）
DEFAULT_NO_PROXY="www.google.cn,www.google.com,connectivitycheck.gstatic.com,connectivitycheck.android.com"

# 合并默认 + 用户配置的 NO_PROXY_LIST
get_no_proxy_list() {
    _user_list="${NO_PROXY_LIST:-}"
    if [ -n "$_user_list" ]; then
        echo "${DEFAULT_NO_PROXY},${_user_list}"
    else
        echo "$DEFAULT_NO_PROXY"
    fi
}

# curl 统一代理包装：配置了 PROXY_URL 则走代理，否则直连
# 支持 EXTRA_NO_PROXY 环境变量追加额外的 no_proxy 条目
curl_with_proxy() {
    _proxy="${PROXY_URL:-}"
    if [ -z "$_proxy" ]; then
        curl "$@"
    else
        _noproxy="$(get_no_proxy_list)"
        _extra="${EXTRA_NO_PROXY:-}"
        [ -n "$_extra" ] && _noproxy="${_noproxy},${_extra}"
        curl --proxy "$_proxy" --noproxy "$_noproxy" "$@"
    fi
}

# 显示帮助信息
show_help() {
    cat << EOF
广东科学技术职业学院 锐捷网络认证助手

用法: $0 [选项]

选项:
  --student            使用学生账号模式 (默认)
  --teacher            使用教师账号模式
  -u, --username 用户名  指定用户名
  -p, --password 密码   指定密码
  --operator 运营商     指定运营商: DianXin(电信) 或 LianTong(联通，默认电信)
  --proxy URL          设置 HTTP 代理地址（如 http://127.0.0.1:7890）
  -d, --daemon          以后台守护进程模式运行
  --stop               停止守护进程
  --status, --info      查看网络与认证状态
  --logout              下线（断开认证）
  --setup               交互式配置账号信息（含运营商）
  --health-status       查看健康监听状态
  --health-enable 时长   启用健康监听: 1d / 3d / 7d / permanent
  --health-disable      关闭健康监听
  --health-log          查看健康监听日志（可配合 --lines/--level/--type）
  --runtime-status      查看运行环境摘要
  --json                以 JSON 输出状态/健康/运行环境信息
  --lines N             配合 --health-log 指定返回行数
  --level LEVEL         配合 --health-log 过滤级别
  --type TYPE           配合 --health-log 过滤类型
  -v, --verbose         显示详细调试信息（排查问题时使用）
  -h, --help           显示帮助信息
  -V, --version        显示版本号

示例:
  $0 --student -u 2023000001 -p 123456
  $0 --teacher -u T00001 -p 123456
  $0 --proxy http://127.0.0.1:7890 --student -u 2023000001 -p 123456
  $0 --daemon
  $0 --setup
  $0 --health-enable 3d --json
  $0 --health-status --json

无参数运行时：已存在配置则直接认证；未配置且当前终端可交互时进入交互式配置。
EOF
}
