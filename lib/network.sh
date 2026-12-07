#!/bin/bash
# ========================================
# 网络检测与认证模块
# 对齐已验证的工作脚本逻辑
# ========================================

# 构建认证URL (从 index.jsp 替换为 InterFace.do?method=login)
build_login_url() {
    _login_page_url="$1"
    if [ -z "$_login_page_url" ]; then
        return 1
    fi

    _login_url=$(echo "$_login_page_url" | awk -F'?' '{print $1}')
    if echo "$_login_url" | grep -q "index.jsp"; then
        _login_url="${_login_url/index.jsp/InterFace.do?method=login}"
    fi
    echo "$_login_url"
}

# 精确读取 portal URL 的单个查询参数。
# 不能直接 grep "mac="，否则会把 apmac 的值也拼进来。
get_portal_param() {
    _param_url="$1"
    _param_name="$2"
    _param_query="${_param_url#*\?}"

    while true; do
        _param_pair="${_param_query%%&*}"
        case "$_param_pair" in
            "${_param_name}="*)
                printf '%s' "${_param_pair#*=}"
                return 0
                ;;
        esac
        [ "$_param_query" = "$_param_pair" ] && break
        _param_query="${_param_query#*&}"
    done
    return 0
}

# 从校园网探测响应中读取门户地址。校园网可能把地址放在 HTTP
# Location 响应头中（302），也可能放在正文的 location='...' 脚本中。
# curl 默认不会跟随重定向，因此必须同时检查响应头和正文。
get_login_page_url() {
    _portal_response="$(curl_with_proxy -sS --connect-timeout 5 --max-time 15 \
        -D - -o - "http://www.google.cn/generate_204" 2>/dev/null)" || true

    _portal_url="$(printf '%s\n' "$_portal_response" | awk '
        /^HTTP\// { in_headers = 1; next }
        in_headers && /^[[:space:]]*$/ { in_headers = 0; next }
        in_headers && tolower($0) ~ /^location:[[:space:]]*/ {
            sub(/^[^:]*:[[:space:]]*/, "")
            gsub(/\r/, "")
            location = $0
        }
        END { print location }
    ')"
    if [ -n "$_portal_url" ]; then
        printf '%s' "$_portal_url"
        return 0
    fi

    # 兼容仍然通过页面脚本输出门户地址的旧认证网关。
    _portal_url="$(printf '%s\n' "$_portal_response" | awk -F "'" \
        '$2 ~ /^https?:\/\// { print $2; exit }')"
    if [ -z "$_portal_url" ]; then
        _portal_url="$(printf '%s\n' "$_portal_response" | awk -F '"' \
            '$2 ~ /^https?:\/\// { print $2; exit }')"
    fi
    printf '%s' "$_portal_url"
}

# 获取服务类型
# 用法: get_service_type [account_type] [operator]
# operator 优先，account_type 次之，默认 DianXin
get_service_type() {
    _account_type="${1:-student}"
    _operator="${2:-${OPERATOR:-DianXin}}"
    # 优先用显式传入的 operator（配置中可指定联通），否则按账号类型推断
    if [ -n "$_operator" ] && [ "$_operator" != "DianXin" ]; then
        echo "$_operator"
    elif [ "$_account_type" = "teacher" ]; then
        echo "default"
    else
        echo "DianXin"
    fi
}

# 检查网络是否已连接 (HTTP 204 = 已认证)
# 显式区分: 204=在线, 000=超时/不可达, 其他=异常
check_network() {
    NETWORK_CHECK_RESULT="unknown"
    _code=$(curl_with_proxy -sS -I --connect-timeout 3 --max-time 5 -o /dev/null -w "%{http_code}" http://www.google.cn/generate_204 2>/dev/null)
    case "$_code" in
        204) NETWORK_CHECK_RESULT="online"; return 0 ;;
        000|'') NETWORK_CHECK_RESULT="unknown"; return 2 ;;
        *) NETWORK_CHECK_RESULT="offline"; return 1 ;;
    esac
}

# 执行完整登录流程 (对齐工作脚本逻辑)
do_login() {
    _username="$1"
    _password="$2"
    _account_type="${3:-student}"
    _operator="${4:-${OPERATOR:-DianXin}}"
    _mode="${5:-ensure}"
    # 供守护进程区分“脚本完成了认证”和“用户/上游已经恢复网络”。
    # 默认保持 failed，只有下面两条明确的成功路径会更新。
    LOGIN_RESULT_KIND="failed"

    # 函数入口立即清理上次的 EXTRA_NO_PROXY，RETURN trap 确保任何退出路径都清理
    unset EXTRA_NO_PROXY 2>/dev/null
    trap 'unset EXTRA_NO_PROXY 2>/dev/null' RETURN

    # 检查是否已连接
    log_step "检查网络连接状态..."
    if [ "$_mode" != "reauth" ] && check_network; then
        LOGIN_RESULT_KIND="already_online"
        log_success "网络连接正常，无需认证"
        return 0
    fi

    log_warning "未检测到网络连接，开始认证流程..."

    # 获取登录页面URL (对齐工作脚本: curl generate_204 + awk 提取)
    log_step "获取登录页面URL..."
    _login_page_url="$(get_login_page_url)"

    if [ -z "$_login_page_url" ]; then
        log_error "无法获取登录页面URL"
        return 1
    fi

    log_success "获取成功: $_login_page_url"

    # verbose 模式输出调试信息
    if [ "$VERBOSE" = "true" ]; then
        echo ""
        echo "[VERBOSE] portal URL: $_login_page_url"
    fi

    # 动态提取 portal 域名，追加到当次 no_proxy（防御性措施）
    _portal_host="$(echo "$_login_page_url" | sed -E 's|^https?://([^/:]+).*$|\1|')"
    if [ -n "$_portal_host" ] && ! echo "$(get_no_proxy_list)" | grep -q "$_portal_host"; then
        export EXTRA_NO_PROXY="$_portal_host"
    fi

    # 构建登录URL
    _login_url="$(build_login_url "$_login_page_url")"
    if [ -z "$_login_url" ]; then
        log_error "无法构建登录URL"
        return 1
    fi
    save_portal_origin "$_login_page_url"

    log_info "认证URL: $_login_url"

    # 从 portal URL 动态提取参数，构建 queryString
    _wlanuserip=$(get_portal_param "$_login_page_url" wlanuserip)
    _wlanacname=$(get_portal_param "$_login_page_url" wlanacname)
    _nasip=$(get_portal_param "$_login_page_url" nasip)
    _mac=$(get_portal_param "$_login_page_url" mac)
    _nasid=$(get_portal_param "$_login_page_url" nasid)
    _vid=$(get_portal_param "$_login_page_url" vid)
    _url=$(get_portal_param "$_login_page_url" url)
    _ssid=$(get_portal_param "$_login_page_url" ssid)
    _snmpagentip=$(get_portal_param "$_login_page_url" snmpagentip)
    _t=$(get_portal_param "$_login_page_url" t)
    _apmac=$(get_portal_param "$_login_page_url" apmac)
    _port=$(get_portal_param "$_login_page_url" port)
    _nasportid=$(get_portal_param "$_login_page_url" nasportid)

    # 统计缺失的关键参数数量，过多缺失时直接失败，避免使用过期或他人的网络参数
    _missing=0
    [ -z "$_wlanuserip" ] && _missing=$((_missing + 1))
    [ -z "$_wlanacname" ] && _missing=$((_missing + 1))
    [ -z "$_nasip" ]      && _missing=$((_missing + 1))
    [ -z "$_mac" ]        && _missing=$((_missing + 1))
    [ -z "$_nasid" ]      && _missing=$((_missing + 1))
    [ -z "$_vid" ]        && _missing=$((_missing + 1))   # vid 缺失率高，服务器可能校验

    if [ "$_missing" -ge 3 ]; then
        log_error "登录页面缺少关键认证参数($_missing个)，无法安全构建 queryString"
        log_warning "请确认当前网络已被锐捷门户重定向，或使用 -v 查看 portal URL"
        return 1
    fi

    # 原样保留门户返回的设备定位参数。port/nasportid 在部分校园网会参与
    # NAS 设备匹配，丢弃它们会被服务器判定为“WEB认证设备未注册”。
    [ -n "$_t" ] || _t="wireless-v2"
    _queryString="wlanuserip=${_wlanuserip}&wlanacname=${_wlanacname}&ssid=${_ssid}&nasip=${_nasip}&snmpagentip=${_snmpagentip}&mac=${_mac}&t=${_t}&url=${_url}&apmac=${_apmac}&nasid=${_nasid}&vid=${_vid}&port=${_port}&nasportid=${_nasportid}"
    _queryString="${_queryString//&/%2526}"
    _queryString="${_queryString//=/%253D}"

    _service="$(get_service_type "$_account_type" "$_operator")"

    if [ "$VERBOSE" = "true" ]; then
        echo "[VERBOSE] queryString: $_queryString"
        echo "[VERBOSE] service: $_service"
    fi

    # 发送认证请求 (对齐工作脚本的 curl 参数)
    log_step "向认证服务器发送请求..."
    log_info "用户名: $_username"
    log_info "账号类型: $_account_type"

    # queryString 已按锐捷协议完成两层编码；必须用 --data 原样发送。
    # 再用 --data-urlencode 会多编码一层，服务端无法识别 NAS 设备参数。
    if ! authResult=$(curl_with_proxy -sS --connect-timeout 10 --max-time 30 -A "$USER_AGENT" \
        -e "${_login_page_url}" \
        -b "EPORTAL_COOKIE_USERNAME=; EPORTAL_COOKIE_PASSWORD=; EPORTAL_COOKIE_SERVER=; EPORTAL_COOKIE_SERVER_NAME=; EPORTAL_AUTO_LAND=; EPORTAL_USER_GROUP=; EPORTAL_COOKIE_OPERATORPWD=;" \
        --data-urlencode "userId=${_username}" \
        --data-urlencode "password=${_password}" \
        --data-urlencode "service=${_service}" \
        --data "queryString=${_queryString}" \
        --data-urlencode "operatorPwd=" --data-urlencode "operatorUserId=" \
        --data-urlencode "validcode=" --data-urlencode "passwordEncrypt=false" \
        -H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8" \
        -H "Content-Type: application/x-www-form-urlencoded; charset=UTF-8" \
        "${_login_url}" 2>/dev/null); then
        log_error "认证请求传输失败或超时，稍后重试"
        return 1
    fi

    # 解析认证结果 (对齐工作脚本: 检查 JSON result 字段)
    echo ""
    log_step "解析认证服务器响应..."

    # jq is an installation dependency. Parse JSON instead of depending on
    # spacing, and never turn HTML/invalid responses into authentication success.
    if ! _result=$(printf '%s' "$authResult" | jq -ser \
        'if length == 1 and (.[0] | type) == "object" then .[0].result | select(type == "string" and length > 0) else empty end' 2>/dev/null); then
        log_error "认证服务器返回无效响应，无法确认认证结果"
        return 1
    fi
    _message=$(printf '%s' "$authResult" | jq -r '.message // "无详细信息"' 2>/dev/null)
    if [ "$_result" != "success" ]; then
        log_error "认证失败! 错误信息: $_message"
        return 1
    fi
    log_info "服务器接受认证请求，正在验证网络连接"

    echo ""

    # 验证认证结果 (对齐工作脚本: sleep 2 后检查 HTTP 204)
    log_step "验证网络连接状态..."
    sleep 2

    if check_network; then
        LOGIN_RESULT_KIND="authenticated"
        echo ""
        log_success "=========================================="
        log_success "  校园网认证成功，网络已连接!"
        log_success "=========================================="
        echo ""
        return 0
    else
        echo ""
        log_error "认证可能未成功，网络连接失败"
        log_warning "请检查用户名和密码是否正确"
        echo ""
        return 1
    fi
}

# 从门户 URL 提取 origin (scheme://host[:port])
extract_portal_origin() {
    _origin_url="$1"
    case "$_origin_url" in
        http://*/*|https://*/*|http://*|https://*)
            _origin_scheme="${_origin_url%%://*}"
            _origin_rest="${_origin_url#*://}"
            _origin_authority="${_origin_rest%%/*}"
            _origin_authority="${_origin_authority%%\?*}"
            if [ -n "$_origin_authority" ] && ! printf '%s' "$_origin_authority" | LC_ALL=C grep -q '[[:space:][:cntrl:]@]'; then
                printf '%s://%s\n' "$_origin_scheme" "$_origin_authority"
                return 0
            fi
            ;;
    esac
    return 1
}

# 持久化记录最近一次验证有效的门户 origin
save_portal_origin() {
    _origin_file="${PORTAL_ORIGIN_FILE:-${CONFIG_DIR}/last_portal_origin}"
    _origin_val="$(extract_portal_origin "$1")" || return 0
    mkdir -p "$(dirname "$_origin_file")" 2>/dev/null || return 0
    printf '%s\n' "$_origin_val" > "$_origin_file" 2>/dev/null || true
}

# 读取缓存的门户 origin，无效或缺失时回退至默认学校门户地址
load_portal_origin() {
    _origin_file="${PORTAL_ORIGIN_FILE:-${CONFIG_DIR}/last_portal_origin}"
    if [ -f "$_origin_file" ]; then
        _cached_origin="$(head -n 1 "$_origin_file" 2>/dev/null | tr -d '\r')"
        if _valid_origin="$(extract_portal_origin "$_cached_origin")"; then
            printf '%s\n' "$_valid_origin"
            return 0
        fi
    fi
    printf '%s\n' "${RUIJIE_DEFAULT_PORTAL_ORIGIN:-http://10.30.252.71}"
}

# 执行下线操作
# 用法: do_logout [username]
# 返回: 0=成功/已离线, 1=失败(网络仍在线)
do_logout() {
    _username="${1:-${USERNAME:-}}"

    if [ -z "$_username" ]; then
        log_error "下线需要提供用户名"
        return 1
    fi

    # 函数入口清理 EXTRA_NO_PROXY
    unset EXTRA_NO_PROXY 2>/dev/null
    trap 'unset EXTRA_NO_PROXY 2>/dev/null' RETURN

    log_step "正在发送下线请求..."

    # 获取 portal URL 以构建 logout 地址
    _login_page_url="$(get_login_page_url)"

    if [ -n "$_login_page_url" ] && echo "$_login_page_url" | grep -q "index.jsp"; then
        _logout_url="$(build_login_url "$_login_page_url" | sed 's/method=login/method=logout/')"
    else
        _logout_url="$(load_portal_origin)/eportal/InterFace.do?method=logout"
    fi

    _logout_host="$(echo "$_logout_url" | sed -E 's|^https?://([^/:]+).*$|\1|')"
    if [ -n "$_logout_host" ] && ! echo "$(get_no_proxy_list)" | grep -q "$_logout_host"; then
        export EXTRA_NO_PROXY="$_logout_host"
    fi

    log_info "下线URL: $_logout_url"

    _result=$(curl_with_proxy -sS --connect-timeout 10 --max-time 30 -A "$USER_AGENT" \
        -b "EPORTAL_COOKIE_USERNAME=; EPORTAL_COOKIE_PASSWORD=; EPORTAL_COOKIE_SERVER=; EPORTAL_COOKIE_SERVER_NAME=; EPORTAL_AUTO_LAND=; EPORTAL_USER_GROUP=; EPORTAL_COOKIE_OPERATORPWD=;" \
        -d "userId=${_username}" \
        -H "Content-Type: application/x-www-form-urlencoded; charset=UTF-8" \
        "${_logout_url}" 2>&1)

    # 解析响应：成功时 result=true 或包含 success
    if echo "$_result" | grep -qiE '"result"[[:space:]]*:[[:space:]]*true|result.*:.*success'; then
        log_success "下线成功"
        return 0
    fi

    # 非JSON或失败，验证是否真的离线了
    if check_network; then
        log_warning "下线请求可能失败（网络仍在线）"
        log_info "服务器响应: ${_result:-无响应}"
        return 1
    else
        log_success "已离线"
        return 0
    fi
}
