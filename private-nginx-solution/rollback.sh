#!/bin/bash

# S3代理服务回滚脚本
# 用于快速回滚Flask应用和Nginx配置修改

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 日志函数
log() {
    echo -e "$1"
}

success() {
    log "${GREEN}✅ $1${NC}"
}

failure() {
    log "${RED}❌ $1${NC}"
}

warning() {
    log "${YELLOW}⚠️  $1${NC}"
}

info() {
    log "${BLUE}ℹ️  $1${NC}"
}

# 检查root权限
check_permissions() {
    if [ "$EUID" -ne 0 ]; then
        failure "请使用sudo运行此脚本"
        exit 1
    fi
}

# 查找最新备份
find_latest_backup() {
    local backup_base="/opt/backups"
    
    if [ ! -d "$backup_base" ]; then
        failure "备份目录不存在: $backup_base"
        exit 1
    fi
    
    local latest_backup=$(ls -1t "$backup_base" | head -n1)
    
    if [ -z "$latest_backup" ]; then
        failure "未找到备份文件"
        exit 1
    fi
    
    echo "$backup_base/$latest_backup"
}

# 列出可用备份
list_backups() {
    local backup_base="/opt/backups"
    
    if [ ! -d "$backup_base" ]; then
        warning "备份目录不存在: $backup_base"
        return 1
    fi
    
    info "可用备份列表:"
    ls -la "$backup_base" | grep "^d" | awk '{print $9}' | grep -E "^[0-9]{8}_[0-9]{6}$" | sort -r | head -10
}

# 验证备份完整性
verify_backup() {
    local backup_dir="$1"
    
    info "验证备份完整性: $backup_dir"
    
    local missing_files=0
    
    if [ ! -f "$backup_dir/s3-proxy.py.backup" ]; then
        warning "Flask应用备份文件缺失"
        ((missing_files++))
    else
        success "Flask应用备份文件存在"
    fi
    
    if [ ! -f "$backup_dir/s3-proxy.conf.backup" ]; then
        warning "Nginx配置备份文件缺失"
        ((missing_files++))
    else
        success "Nginx配置备份文件存在"
    fi
    
    if [ $missing_files -gt 0 ]; then
        failure "备份不完整，缺失 $missing_files 个文件"
        return 1
    fi
    
    success "备份完整性验证通过"
    return 0
}

# 回滚Flask应用
rollback_flask() {
    local backup_dir="$1"
    
    info "回滚Flask应用..."
    
    # 停止服务
    info "停止s3-proxy服务..."
    systemctl stop s3-proxy.service
    
    # 恢复备份文件
    if [ -f "$backup_dir/s3-proxy.py.backup" ]; then
        cp "$backup_dir/s3-proxy.py.backup" /opt/s3-proxy/s3-proxy.py
        chmod +x /opt/s3-proxy/s3-proxy.py
        chown root:root /opt/s3-proxy/s3-proxy.py
        success "Flask应用文件已恢复"
    else
        failure "Flask应用备份文件不存在"
        return 1
    fi
    
    # 启动服务
    info "启动s3-proxy服务..."
    systemctl start s3-proxy.service
    
    # 等待服务启动
    sleep 5
    
    # 验证服务状态
    if systemctl is-active --quiet s3-proxy.service; then
        success "Flask应用回滚成功"
        return 0
    else
        failure "Flask应用启动失败"
        return 1
    fi
}

# 回滚Nginx配置
rollback_nginx() {
    local backup_dir="$1"
    
    info "回滚Nginx配置..."
    
    # 恢复备份文件
    if [ -f "$backup_dir/s3-proxy.conf.backup" ]; then
        cp "$backup_dir/s3-proxy.conf.backup" /etc/nginx/conf.d/s3-proxy.conf
        success "Nginx配置文件已恢复"
    else
        failure "Nginx配置备份文件不存在"
        return 1
    fi
    
    # 验证配置语法
    if nginx -t; then
        success "Nginx配置语法正确"
    else
        failure "Nginx配置语法错误"
        return 1
    fi
    
    # 重新加载nginx
    info "重新加载Nginx配置..."
    systemctl reload nginx
    
    # 等待配置生效
    sleep 2
    
    # 验证nginx状态
    if systemctl is-active --quiet nginx; then
        success "Nginx配置回滚成功"
        return 0
    else
        failure "Nginx重新加载失败"
        return 1
    fi
}

# 验证回滚结果
verify_rollback() {
    info "验证回滚结果..."
    
    # 检查服务状态
    if systemctl is-active --quiet nginx; then
        success "Nginx服务运行正常"
    else
        failure "Nginx服务异常"
    fi
    
    if systemctl is-active --quiet s3-proxy.service; then
        success "S3-Proxy服务运行正常"
    else
        failure "S3-Proxy服务异常"
    fi
    
    # 基本功能测试
    if curl -s http://127.0.0.1:8080/health | grep -q "OK"; then
        success "Flask应用健康检查通过"
    else
        warning "Flask应用健康检查失败"
    fi
    
    # 检查是否还有新增的响应头（应该被移除）
    local response=$(curl -I http://127.0.0.1/ 2>/dev/null)
    
    if echo "$response" | grep -q "Access-Control-Allow-Origin"; then
        warning "CORS头部仍然存在（可能回滚不完整）"
    else
        success "CORS头部已移除"
    fi
}

# 交互式备份选择
interactive_backup_selection() {
    list_backups
    
    echo ""
    read -p "请输入要回滚的备份目录名称（格式：YYYYMMDD_HHMMSS），或按Enter使用最新备份: " backup_name
    
    if [ -z "$backup_name" ]; then
        find_latest_backup
    else
        echo "/opt/backups/$backup_name"
    fi
}

# 确认回滚操作
confirm_rollback() {
    local backup_dir="$1"
    
    warning "即将执行回滚操作"
    info "备份目录: $backup_dir"
    info "这将恢复以下组件到之前的状态:"
    info "  - Flask应用 (/opt/s3-proxy/s3-proxy.py)"
    info "  - Nginx配置 (/etc/nginx/conf.d/s3-proxy.conf)"
    
    echo ""
    read -p "确认执行回滚操作？(y/N): " confirm
    
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        info "回滚操作已取消"
        exit 0
    fi
}

# 主函数
main() {
    local backup_dir=""
    local interactive=false
    
    # 参数处理
    while [[ $# -gt 0 ]]; do
        case $1 in
            -i|--interactive)
                interactive=true
                shift
                ;;
            -b|--backup)
                backup_dir="$2"
                shift 2
                ;;
            -l|--list)
                list_backups
                exit 0
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                failure "未知参数: $1"
                usage
                exit 1
                ;;
        esac
    done
    
    log "=========================================="
    log "S3代理服务回滚脚本"
    log "时间: $(date)"
    log "=========================================="
    
    check_permissions
    
    # 确定备份目录
    if [ "$interactive" = true ]; then
        backup_dir=$(interactive_backup_selection)
    elif [ -z "$backup_dir" ]; then
        backup_dir=$(find_latest_backup)
        info "使用最新备份: $backup_dir"
    else
        if [ ! -d "$backup_dir" ]; then
            failure "指定的备份目录不存在: $backup_dir"
            exit 1
        fi
    fi
    
    # 验证备份
    if ! verify_backup "$backup_dir"; then
        exit 1
    fi
    
    # 确认回滚
    confirm_rollback "$backup_dir"
    
    # 执行回滚
    local rollback_issues=0
    
    if ! rollback_flask "$backup_dir"; then
        ((rollback_issues++))
    fi
    
    if ! rollback_nginx "$backup_dir"; then
        ((rollback_issues++))
    fi
    
    # 验证回滚结果
    verify_rollback
    
    # 显示结果
    log "\n=========================================="
    log "回滚完成"
    log "=========================================="
    
    if [ $rollback_issues -eq 0 ]; then
        success "回滚完全成功！"
        info "系统已恢复到备份时的状态"
        info "备份位置: $backup_dir"
        exit 0
    else
        warning "回滚完成，但有 $rollback_issues 个问题需要检查"
        info "请检查服务状态和日志文件"
        exit 1
    fi
}

# 使用说明
usage() {
    echo "S3代理服务回滚脚本"
    echo ""
    echo "用法: sudo $0 [选项]"
    echo ""
    echo "选项:"
    echo "  -i, --interactive    交互式选择备份"
    echo "  -b, --backup DIR     指定备份目录"
    echo "  -l, --list           列出可用备份"
    echo "  -h, --help           显示帮助信息"
    echo ""
    echo "示例:"
    echo "  sudo $0                              # 使用最新备份回滚"
    echo "  sudo $0 -i                           # 交互式选择备份"
    echo "  sudo $0 -b /opt/backups/20250729_100000  # 使用指定备份"
    echo "  sudo $0 -l                           # 列出可用备份"
}

# 执行主函数
main "$@"
