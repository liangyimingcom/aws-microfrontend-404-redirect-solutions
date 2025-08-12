#!/bin/bash

# S3代理服务完整验证脚本
# 用于验证Flask应用中文文件名修复和Nginx响应头配置

# 配置变量
DOMAIN="${1:-your-alb-dns}"  # 从命令行参数获取域名，或使用默认值
LOG_FILE="/tmp/s3-proxy-verification-$(date +%Y%m%d_%H%M%S).log"

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log() {
    echo -e "$1" | tee -a "$LOG_FILE"
}

# 成功标记
success() {
    log "${GREEN}✅ $1${NC}"
}

# 失败标记
failure() {
    log "${RED}❌ $1${NC}"
}

# 警告标记
warning() {
    log "${YELLOW}⚠️  $1${NC}"
}

# 信息标记
info() {
    log "${BLUE}ℹ️  $1${NC}"
}

# 检查HTTP响应
check_http_response() {
    local url="$1"
    local description="$2"
    local expected_status="${3:-200}"
    
    info "测试: $description"
    info "URL: $url"
    
    response=$(curl -I "$url" 2>/dev/null)
    status_code=$(echo "$response" | head -n1 | cut -d' ' -f2)
    
    if [ "$status_code" = "$expected_status" ]; then
        success "HTTP状态码: $status_code"
    else
        failure "HTTP状态码: $status_code (期望: $expected_status)"
        return 1
    fi
    
    return 0
}

# 检查响应头
check_header() {
    local url="$1"
    local header_name="$2"
    local expected_value="$3"
    
    response=$(curl -I "$url" 2>/dev/null)
    
    if echo "$response" | grep -qi "$header_name"; then
        actual_value=$(echo "$response" | grep -i "$header_name" | cut -d':' -f2- | tr -d ' \r\n')
        if [ -n "$expected_value" ] && [ "$actual_value" != "$expected_value" ]; then
            warning "$header_name: $actual_value (期望: $expected_value)"
        else
            success "$header_name: $actual_value"
        fi
        return 0
    else
        failure "$header_name: 缺失"
        return 1
    fi
}

# 检查所有必需响应头
check_required_headers() {
    local url="$1"
    local description="$2"
    
    info "检查响应头: $description"
    
    local headers_ok=0
    
    check_header "$url" "Access-Control-Allow-Origin" "*" || ((headers_ok++))
    check_header "$url" "Cache-Control" "no-cache" || ((headers_ok++))
    check_header "$url" "Content-Disposition" "inline" || ((headers_ok++))
    check_header "$url" "Vary" "Origin" || ((headers_ok++))
    
    if [ $headers_ok -eq 0 ]; then
        success "所有必需响应头都存在"
        return 0
    else
        failure "$headers_ok 个响应头缺失或不正确"
        return 1
    fi
}

# 主验证函数
main_verification() {
    log "=========================================="
    log "S3代理服务完整验证开始"
    log "时间: $(date)"
    log "域名: $DOMAIN"
    log "=========================================="
    
    local total_tests=0
    local failed_tests=0
    
    # 测试用例定义
    declare -a test_cases=(
        "http://$DOMAIN/ 根目录访问"
        "http://$DOMAIN/aaa/index.html HTML文件访问"
        "http://$DOMAIN/aaa/img/info.2a2d8be7.svg 英文SVG文件"
        "http://$DOMAIN/aaa/img/17%E8%AF%B4%E6%98%8E.2a2d8be7.svg 中文SVG文件"
        "http://$DOMAIN/aaa/nonexistent.html 404重定向测试"
    )
    
    # 执行基本HTTP测试
    for test_case in "${test_cases[@]}"; do
        url=$(echo "$test_case" | cut -d' ' -f1)
        description=$(echo "$test_case" | cut -d' ' -f2-)
        
        log "\n--- 测试 $((++total_tests)): $description ---"
        
        if check_http_response "$url" "$description"; then
            check_required_headers "$url" "$description" || ((failed_tests++))
        else
            ((failed_tests++))
        fi
    done
    
    # 特殊测试：跨域功能
    log "\n--- 特殊测试: 跨域功能 ---"
    ((total_tests++))
    
    info "测试CORS功能"
    cors_response=$(curl -I -H "Origin: https://example.com" "http://$DOMAIN/" 2>/dev/null)
    
    if echo "$cors_response" | grep -q "Access-Control-Allow-Origin: \*"; then
        success "CORS功能正常"
        if echo "$cors_response" | grep -q "Vary: Origin"; then
            success "Vary头正确设置"
        else
            warning "Vary头缺失"
        fi
    else
        failure "CORS功能异常"
        ((failed_tests++))
    fi
    
    # 特殊测试：中文文件名功能
    log "\n--- 特殊测试: 中文文件名功能 ---"
    ((total_tests++))
    
    info "测试中文文件名处理"
    chinese_url="http://$DOMAIN/aaa/img/%E6%94%BE%E5%A4%A7.317f1b30.svg"
    chinese_response=$(curl -I "$chinese_url" 2>/dev/null)
    
    if echo "$chinese_response" | grep -q "HTTP/1.1 200 OK"; then
        success "中文文件名访问成功"
        if echo "$chinese_response" | grep -q "X-S3-Key:.*%"; then
            success "响应头URL编码正确"
        else
            warning "响应头编码可能有问题"
        fi
    else
        failure "中文文件名访问失败"
        ((failed_tests++))
    fi
    
    # 特殊测试：404重定向功能详细验证
    log "\n--- 特殊测试: 404重定向功能详细验证 ---"
    ((total_tests++))
    
    info "测试子目录404重定向"
    redirect_response=$(curl -I "http://$DOMAIN/aaa/test-missing-file.js" 2>/dev/null)
    
    if echo "$redirect_response" | grep -q "X-Subdirectory-Redirect: true"; then
        success "子目录重定向功能正常"
        if echo "$redirect_response" | grep -q "X-Redirected-From:"; then
            success "重定向源路径记录正确"
        fi
        if echo "$redirect_response" | grep -q "X-Redirected-To:"; then
            success "重定向目标路径记录正确"
        fi
    else
        failure "子目录重定向功能异常"
        ((failed_tests++))
    fi
    
    # 服务状态检查
    log "\n--- 服务状态检查 ---"
    
    info "检查服务健康状态"
    if curl -s "http://$DOMAIN/health" | grep -q "OK"; then
        success "健康检查端点正常"
    else
        warning "健康检查端点异常"
    fi
    
    # 缓存管理接口检查
    info "检查缓存管理接口"
    cache_status=$(curl -s "http://$DOMAIN/admin/cache/status" 2>/dev/null)
    if echo "$cache_status" | grep -q "cache_dir"; then
        success "缓存状态接口正常"
    else
        warning "缓存状态接口异常"
    fi
    
    # 生成测试报告
    log "\n=========================================="
    log "验证结果汇总"
    log "=========================================="
    log "总测试数: $total_tests"
    log "失败测试数: $failed_tests"
    log "成功率: $(( (total_tests - failed_tests) * 100 / total_tests ))%"
    
    if [ $failed_tests -eq 0 ]; then
        success "所有测试通过！系统运行正常。"
        log "日志文件: $LOG_FILE"
        return 0
    else
        failure "$failed_tests 个测试失败，请检查系统配置。"
        log "日志文件: $LOG_FILE"
        return 1
    fi
}

# 使用说明
usage() {
    echo "用法: $0 [域名]"
    echo "示例: $0 your-alb-dns.amazonaws.com"
    echo "如果不提供域名，将使用默认值 'your-alb-dns'"
}

# 参数检查
if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    usage
    exit 0
fi

if [ -z "$1" ]; then
    warning "未提供域名，使用默认值: $DOMAIN"
    warning "请使用实际域名运行: $0 your-actual-domain.com"
fi

# 执行主验证
main_verification

exit $?
