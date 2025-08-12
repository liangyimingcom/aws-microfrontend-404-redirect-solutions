#!/bin/bash

# S3代理服务快速部署脚本
# 自动执行Flask应用修复和Nginx响应头配置

set -e  # 遇到错误立即退出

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

# 创建备份
create_backup() {
    local backup_dir="/opt/backups/$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$backup_dir"
    
    info "创建备份到: $backup_dir"
    
    # 备份Flask应用
    if [ -f "/opt/s3-proxy/s3-proxy.py" ]; then
        cp /opt/s3-proxy/s3-proxy.py "$backup_dir/s3-proxy.py.backup"
        success "Flask应用已备份"
    fi
    
    # 备份Nginx配置
    if [ -f "/etc/nginx/conf.d/s3-proxy.conf" ]; then
        cp /etc/nginx/conf.d/s3-proxy.conf "$backup_dir/s3-proxy.conf.backup"
        success "Nginx配置已备份"
    fi
    
    # 记录服务状态
    systemctl status nginx > "$backup_dir/nginx_status_before.txt" 2>&1 || true
    systemctl status s3-proxy.service > "$backup_dir/s3proxy_status_before.txt" 2>&1 || true
    
    echo "$backup_dir" > /tmp/backup_location
    success "备份完成: $backup_dir"
}

# 部署Flask应用修复
deploy_flask_fix() {
    info "部署Flask应用修复..."
    
    # 检查配置变量
    if [ -z "$S3_BUCKET" ] || [ -z "$AWS_REGION" ]; then
        warning "请设置环境变量:"
        warning "export S3_BUCKET='your-bucket-name'"
        warning "export AWS_REGION='your-region'"
        warning "使用默认配置继续..."
    fi
    
    # 创建修复后的代码
    cat > /tmp/s3-proxy-fixed.py << 'EOF'
#!/usr/bin/env python3

import boto3
import os
import glob
import urllib.parse  # 新增导入
from flask import Flask, request, Response, abort, jsonify
from botocore.exceptions import ClientError
import mimetypes
import time

app = Flask(__name__)

# S3配置
BUCKET_NAME = os.environ.get('S3_BUCKET', 'poc-minimal-153705321444-eu-central-1')
REGION = os.environ.get('AWS_REGION', 'eu-central-1')

# 创建S3客户端
s3_client = boto3.client('s3', region_name=REGION)

# 缓存配置
CACHE_DIR = '/var/cache/s3-proxy'
CACHE_TTL = 60  # 1分钟

def ensure_cache_dir():
    os.makedirs(CACHE_DIR, exist_ok=True)

def get_cache_path(key):
    return os.path.join(CACHE_DIR, key.replace('/', '_'))

def is_cache_valid(cache_path):
    if not os.path.exists(cache_path):
        return False
    cache_age = time.time() - os.path.getmtime(cache_path)
    return cache_age < CACHE_TTL

def get_s3_object(key):
    try:
        response = s3_client.get_object(Bucket=BUCKET_NAME, Key=key)
        return response['Body'].read(), response.get('ContentType', 'application/octet-stream')
    except ClientError as e:
        if e.response['Error']['Code'] == 'NoSuchKey':
            return None, None
        raise

def serve_from_cache_or_s3(key, force_refresh=False):
    ensure_cache_dir()
    cache_path = get_cache_path(key)
    
    if not force_refresh and is_cache_valid(cache_path):
        with open(cache_path, 'rb') as f:
            content = f.read()
        content_type = mimetypes.guess_type(key)[0] or 'application/octet-stream'
        return content, content_type
    
    content, content_type = get_s3_object(key)
    if content is None:
        return None, None
    
    try:
        with open(cache_path, 'wb') as f:
            f.write(content)
    except Exception as e:
        print(f"Cache write error: {e}")
    
    return content, content_type

def get_subdirectory_from_path(path):
    if not path or path == '/':
        return None
    clean_path = path.strip('/')
    if not clean_path:
        return None
    parts = clean_path.split('/')
    return parts[0] if parts else None

def try_subdirectory_redirect(original_path):
    subdirectory = get_subdirectory_from_path(original_path)
    if not subdirectory:
        return None, None, None
    redirect_key = f"{subdirectory}/index.html"
    content, content_type = serve_from_cache_or_s3(redirect_key)
    if content is not None:
        return content, content_type, redirect_key
    return None, None, None

def try_root_fallback():
    content, content_type = serve_from_cache_or_s3('index.html')
    if content is not None:
        return content, content_type, 'index.html'
    return None, None, None

def safe_header_value(value):
    """安全地处理响应头值，对非ASCII字符进行URL编码"""
    if isinstance(value, str):
        try:
            value.encode('latin-1')
            return value
        except UnicodeEncodeError:
            return urllib.parse.quote(value, safe='/')
    return str(value)

@app.route('/health')
def health():
    return 'OK', 200, {'Content-Type': 'text/plain'}

@app.route('/admin/cache/clear', methods=['POST', 'GET'])
def clear_cache():
    try:
        cache_files = glob.glob(os.path.join(CACHE_DIR, '*'))
        cleared_count = 0
        for cache_file in cache_files:
            if os.path.isfile(cache_file):
                os.remove(cache_file)
                cleared_count += 1
        return jsonify({
            'status': 'success',
            'message': f'Cleared {cleared_count} cache files',
            'cleared_count': cleared_count
        })
    except Exception as e:
        return jsonify({'status': 'error', 'message': str(e)}), 500

@app.route('/admin/cache/status')
def cache_status():
    try:
        cache_files = glob.glob(os.path.join(CACHE_DIR, '*'))
        cache_info = []
        for cache_file in cache_files:
            if os.path.isfile(cache_file):
                stat = os.stat(cache_file)
                age = time.time() - stat.st_mtime
                cache_info.append({
                    'file': os.path.basename(cache_file),
                    'size': stat.st_size,
                    'age_seconds': int(age),
                    'valid': age < CACHE_TTL
                })
        return jsonify({
            'cache_dir': CACHE_DIR,
            'cache_ttl': CACHE_TTL,
            'total_files': len(cache_info),
            'files': cache_info
        })
    except Exception as e:
        return jsonify({'status': 'error', 'message': str(e)}), 500

@app.route('/', defaults={'path': ''})
@app.route('/<path:path>')
def proxy_s3(path):
    force_refresh = request.args.get('refresh') == '1'
    original_path = '/' + path if path else '/'
    
    if not path or path == '/':
        path = 'index.html'
    
    content, content_type = serve_from_cache_or_s3(path, force_refresh)
    
    if content is not None:
        response = Response(content, content_type=content_type)
        response.headers['X-S3-Key'] = safe_header_value(path)
        response.headers['X-Direct-Hit'] = 'true'
        if force_refresh:
            response.headers['X-Cache-Status'] = 'REFRESHED'
        return response
    
    if not path.endswith('/') and not path.endswith('.html'):
        directory_index = f"{path}/index.html"
        content, content_type = serve_from_cache_or_s3(directory_index, force_refresh)
        if content is not None:
            response = Response(content, content_type=content_type)
            response.headers['X-S3-Key'] = safe_header_value(directory_index)
            response.headers['X-Directory-Index'] = 'true'
            if force_refresh:
                response.headers['X-Cache-Status'] = 'REFRESHED'
            return response
    
    if path.endswith('/'):
        directory_index = f"{path}index.html"
        content, content_type = serve_from_cache_or_s3(directory_index, force_refresh)
        if content is not None:
            response = Response(content, content_type=content_type)
            response.headers['X-S3-Key'] = safe_header_value(directory_index)
            response.headers['X-Directory-Index'] = 'true'
            if force_refresh:
                response.headers['X-Cache-Status'] = 'REFRESHED'
            return response
    
    content, content_type, redirect_key = try_subdirectory_redirect(original_path)
    if content is not None:
        response = Response(content, content_type=content_type)
        response.headers['X-Redirected-From'] = safe_header_value(original_path)
        response.headers['X-Redirected-To'] = safe_header_value('/' + redirect_key)
        response.headers['X-Subdirectory-Redirect'] = 'true'
        response.headers['X-S3-Key'] = safe_header_value(redirect_key)
        if force_refresh:
            response.headers['X-Cache-Status'] = 'REFRESHED'
        return response
    
    content, content_type, fallback_key = try_root_fallback()
    if content is not None:
        response = Response(content, content_type=content_type)
        response.headers['X-Redirected-From'] = safe_header_value(original_path)
        response.headers['X-Redirected-To'] = safe_header_value('/' + fallback_key)
        response.headers['X-Root-Fallback'] = 'true'
        response.headers['X-S3-Key'] = safe_header_value(fallback_key)
        if force_refresh:
            response.headers['X-Cache-Status'] = 'REFRESHED'
        return response
    
    abort(404)

if __name__ == '__main__':
    app.run(host='127.0.0.1', port=8080, debug=False)
EOF
    
    # 停止服务
    info "停止s3-proxy服务..."
    systemctl stop s3-proxy.service
    
    # 替换文件
    cp /tmp/s3-proxy-fixed.py /opt/s3-proxy/s3-proxy.py
    chmod +x /opt/s3-proxy/s3-proxy.py
    chown root:root /opt/s3-proxy/s3-proxy.py
    
    # 启动服务
    info "启动s3-proxy服务..."
    systemctl start s3-proxy.service
    
    # 等待服务启动
    sleep 5
    
    # 验证服务状态
    if systemctl is-active --quiet s3-proxy.service; then
        success "Flask应用修复部署成功"
    else
        failure "Flask应用启动失败"
        return 1
    fi
}

# 部署Nginx配置
deploy_nginx_config() {
    info "部署Nginx响应头配置..."
    
    # 创建新的nginx配置
    cat > /tmp/s3-proxy-updated.conf << 'EOF'
server {
    listen 80;
    server_name _;
    
    # 日志配置
    access_log /var/log/nginx/s3-proxy-access.log;
    error_log /var/log/nginx/s3-proxy-error.log;
    
    # 添加必需的响应头
    add_header Access-Control-Allow-Origin "*" always;
    add_header Cache-Control "no-cache" always;
    add_header Content-Disposition "inline" always;
    add_header Vary "Origin" always;
    
    # 代理到本地S3服务
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        
        # 超时设置
        proxy_connect_timeout 30s;
        proxy_send_timeout 30s;
        proxy_read_timeout 30s;
    }
}
EOF
    
    # 替换配置文件
    cp /tmp/s3-proxy-updated.conf /etc/nginx/conf.d/s3-proxy.conf
    
    # 验证配置语法
    if nginx -t; then
        success "Nginx配置语法正确"
    else
        failure "Nginx配置语法错误"
        return 1
    fi
    
    # 平滑重新加载nginx
    info "重新加载Nginx配置..."
    systemctl reload nginx
    
    # 等待配置生效
    sleep 2
    
    # 验证nginx状态
    if systemctl is-active --quiet nginx; then
        success "Nginx配置部署成功"
    else
        failure "Nginx重新加载失败"
        return 1
    fi
}

# 执行验证
run_verification() {
    info "执行部署验证..."
    
    # 基本健康检查
    if curl -s http://127.0.0.1:8080/health | grep -q "OK"; then
        success "Flask应用健康检查通过"
    else
        warning "Flask应用健康检查失败"
    fi
    
    # 检查响应头
    local response=$(curl -I http://127.0.0.1/ 2>/dev/null)
    local headers_ok=0
    
    if echo "$response" | grep -q "Access-Control-Allow-Origin: \*"; then
        success "CORS头部正确"
    else
        warning "CORS头部缺失"
        ((headers_ok++))
    fi
    
    if echo "$response" | grep -q "Cache-Control: no-cache"; then
        success "缓存控制头部正确"
    else
        warning "缓存控制头部缺失"
        ((headers_ok++))
    fi
    
    if echo "$response" | grep -q "Content-Disposition: inline"; then
        success "内容处理头部正确"
    else
        warning "内容处理头部缺失"
        ((headers_ok++))
    fi
    
    if echo "$response" | grep -q "Vary: Origin"; then
        success "缓存变化头部正确"
    else
        warning "缓存变化头部缺失"
        ((headers_ok++))
    fi
    
    if [ $headers_ok -eq 0 ]; then
        success "所有响应头验证通过"
        return 0
    else
        warning "$headers_ok 个响应头验证失败"
        return 1
    fi
}

# 显示部署结果
show_results() {
    local backup_dir=$(cat /tmp/backup_location 2>/dev/null || echo "未知")
    
    log "\n=========================================="
    log "部署完成"
    log "=========================================="
    success "Flask应用中文文件名修复: 已部署"
    success "Nginx响应头配置: 已部署"
    info "备份位置: $backup_dir"
    
    log "\n下一步操作:"
    log "1. 运行完整验证: ./verification_script.sh your-domain.com"
    log "2. 监控服务状态: systemctl status nginx s3-proxy.service"
    log "3. 查看日志: tail -f /var/log/nginx/s3-proxy-*.log"
    
    if [ -n "$1" ]; then
        warning "部署过程中有警告，请检查上述输出"
    fi
}

# 主函数
main() {
    log "=========================================="
    log "S3代理服务快速部署脚本"
    log "时间: $(date)"
    log "=========================================="
    
    check_permissions
    create_backup
    
    local deployment_issues=0
    
    if ! deploy_flask_fix; then
        ((deployment_issues++))
    fi
    
    if ! deploy_nginx_config; then
        ((deployment_issues++))
    fi
    
    if ! run_verification; then
        ((deployment_issues++))
    fi
    
    show_results $deployment_issues
    
    if [ $deployment_issues -eq 0 ]; then
        success "部署完全成功！"
        exit 0
    else
        warning "部署完成，但有 $deployment_issues 个问题需要检查"
        exit 1
    fi
}

# 使用说明
usage() {
    echo "S3代理服务快速部署脚本"
    echo ""
    echo "用法: sudo $0"
    echo ""
    echo "环境变量（可选）:"
    echo "  S3_BUCKET    - S3存储桶名称"
    echo "  AWS_REGION   - AWS区域"
    echo ""
    echo "示例:"
    echo "  export S3_BUCKET='my-bucket'"
    echo "  export AWS_REGION='us-east-1'"
    echo "  sudo $0"
}

# 参数处理
if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    usage
    exit 0
fi

# 执行主函数
main "$@"
