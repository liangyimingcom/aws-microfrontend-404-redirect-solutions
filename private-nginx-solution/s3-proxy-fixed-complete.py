#!/usr/bin/env python3

import boto3
import os
import glob
import urllib.parse  # 新增导入 - 用于URL编码处理
from flask import Flask, request, Response, abort, jsonify
from botocore.exceptions import ClientError
import mimetypes
import time

app = Flask(__name__)

# S3配置 - 请根据实际环境修改
BUCKET_NAME = 'your-s3-bucket-name'  # 修改为实际的S3存储桶名称
REGION = 'your-region'               # 修改为实际的AWS区域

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
    
    # 检查缓存（除非强制刷新）
    if not force_refresh and is_cache_valid(cache_path):
        with open(cache_path, 'rb') as f:
            content = f.read()
        content_type = mimetypes.guess_type(key)[0] or 'application/octet-stream'
        return content, content_type
    
    # 从S3获取
    content, content_type = get_s3_object(key)
    if content is None:
        return None, None
    
    # 保存到缓存
    try:
        with open(cache_path, 'wb') as f:
            f.write(content)
    except Exception as e:
        print(f"Cache write error: {e}")
    
    return content, content_type

def get_subdirectory_from_path(path):
    """从路径中提取子目录名称"""
    if not path or path == '/':
        return None
    
    # 移除开头和结尾的斜杠，然后分割
    clean_path = path.strip('/')
    if not clean_path:
        return None
    
    parts = clean_path.split('/')
    return parts[0] if parts else None

def try_subdirectory_redirect(original_path):
    """尝试子目录级重定向"""
    subdirectory = get_subdirectory_from_path(original_path)
    
    if not subdirectory:
        return None, None, None
    
    # 尝试子目录的index.html
    redirect_key = f"{subdirectory}/index.html"
    content, content_type = serve_from_cache_or_s3(redirect_key)
    
    if content is not None:
        return content, content_type, redirect_key
    
    return None, None, None

def try_root_fallback():
    """尝试回退到根目录index.html"""
    content, content_type = serve_from_cache_or_s3('index.html')
    if content is not None:
        return content, content_type, 'index.html'
    return None, None, None

def safe_header_value(value):
    """
    安全地处理响应头值，对非ASCII字符进行URL编码
    这是修复中文文件名编码问题的核心函数
    """
    if isinstance(value, str):
        try:
            # 尝试latin-1编码
            value.encode('latin-1')
            return value
        except UnicodeEncodeError:
            # 如果失败，使用URL编码，保留路径分隔符
            return urllib.parse.quote(value, safe='/')
    return str(value)

@app.route('/health')
def health():
    return 'OK', 200, {'Content-Type': 'text/plain'}

@app.route('/admin/cache/clear', methods=['POST', 'GET'])
def clear_cache():
    """清除所有缓存"""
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
        return jsonify({
            'status': 'error',
            'message': str(e)
        }), 500

@app.route('/admin/cache/status')
def cache_status():
    """查看缓存状态"""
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
        return jsonify({
            'status': 'error',
            'message': str(e)
        }), 500

@app.route('/', defaults={'path': ''})
@app.route('/<path:path>')
def proxy_s3(path):
    # 检查是否强制刷新
    force_refresh = request.args.get('refresh') == '1'
    original_path = '/' + path if path else '/'
    
    # 清理路径
    if not path or path == '/':
        path = 'index.html'
    
    # 尝试直接获取文件
    content, content_type = serve_from_cache_or_s3(path, force_refresh)
    
    if content is not None:
        response = Response(content, content_type=content_type)
        response.headers['X-S3-Key'] = safe_header_value(path)  # 修改：使用安全函数
        response.headers['X-Direct-Hit'] = 'true'
        if force_refresh:
            response.headers['X-Cache-Status'] = 'REFRESHED'
        return response
    
    # 如果直接访问失败，尝试添加index.html（用于目录访问）
    if not path.endswith('/') and not path.endswith('.html'):
        # 尝试 path/index.html
        directory_index = f"{path}/index.html"
        content, content_type = serve_from_cache_or_s3(directory_index, force_refresh)
        if content is not None:
            response = Response(content, content_type=content_type)
            response.headers['X-S3-Key'] = safe_header_value(directory_index)  # 修改：使用安全函数
            response.headers['X-Directory-Index'] = 'true'
            if force_refresh:
                response.headers['X-Cache-Status'] = 'REFRESHED'
            return response
    
    # 如果以/结尾，尝试添加index.html
    if path.endswith('/'):
        directory_index = f"{path}index.html"
        content, content_type = serve_from_cache_or_s3(directory_index, force_refresh)
        if content is not None:
            response = Response(content, content_type=content_type)
            response.headers['X-S3-Key'] = safe_header_value(directory_index)  # 修改：使用安全函数
            response.headers['X-Directory-Index'] = 'true'
            if force_refresh:
                response.headers['X-Cache-Status'] = 'REFRESHED'
            return response
    
    # 子目录级404重定向
    content, content_type, redirect_key = try_subdirectory_redirect(original_path)
    if content is not None:
        response = Response(content, content_type=content_type)
        response.headers['X-Redirected-From'] = safe_header_value(original_path)  # 修改：使用安全函数
        response.headers['X-Redirected-To'] = safe_header_value('/' + redirect_key)  # 修改：使用安全函数
        response.headers['X-Subdirectory-Redirect'] = 'true'
        response.headers['X-S3-Key'] = safe_header_value(redirect_key)  # 修改：使用安全函数
        if force_refresh:
            response.headers['X-Cache-Status'] = 'REFRESHED'
        return response
    
    # 回退到根目录
    content, content_type, fallback_key = try_root_fallback()
    if content is not None:
        response = Response(content, content_type=content_type)
        response.headers['X-Redirected-From'] = safe_header_value(original_path)  # 修改：使用安全函数
        response.headers['X-Redirected-To'] = safe_header_value('/' + fallback_key)  # 修改：使用安全函数
        response.headers['X-Root-Fallback'] = 'true'
        response.headers['X-S3-Key'] = safe_header_value(fallback_key)  # 修改：使用安全函数
        if force_refresh:
            response.headers['X-Cache-Status'] = 'REFRESHED'
        return response
    
    # 最终404
    abort(404)

if __name__ == '__main__':
    app.run(host='127.0.0.1', port=8080, debug=False)
