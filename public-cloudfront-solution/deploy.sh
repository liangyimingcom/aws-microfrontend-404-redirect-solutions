#!/bin/bash

# CloudFront Functions 简单字符串匹配版本路径支持部署脚本
# 使用方法: ./deploy.sh

set -e

echo "🚀 CloudFront Functions 简单字符串匹配版本路径支持部署"
echo "目标分发: E28VDGJNMN007M (https://dhdm34wda9xny.cloudfront.net)"
echo "========================================"

# 检查AWS CLI
if ! command -v aws &> /dev/null; then
    echo "❌ AWS CLI 未安装，请先安装 AWS CLI"
    exit 1
fi

# 检查AWS配置
if ! aws sts get-caller-identity --profile oversea1 &> /dev/null; then
    echo "❌ AWS CLI 配置 oversea1 不可用，请检查配置"
    exit 1
fi

# 设置变量
FUNCTION_NAME="micro-frontend-functions-rewrite"
REGION="us-east-1"
PROFILE="oversea1"
SOURCE_FILE="viewer-request.js"

echo "📋 部署配置:"
echo "   函数名称: $FUNCTION_NAME"
echo "   AWS区域: $REGION"
echo "   AWS配置: $PROFILE"
echo "   源文件: $SOURCE_FILE"
echo ""

# 检查函数代码文件
if [ ! -f "$SOURCE_FILE" ]; then
    echo "❌ 找不到 $SOURCE_FILE 文件"
    exit 1
fi

echo "🔍 检查现有函数..."

# 获取当前ETag
CURRENT_ETAG=$(aws cloudfront describe-function \
    --name "$FUNCTION_NAME" \
    --stage DEVELOPMENT \
    --region "$REGION" \
    --profile "$PROFILE" \
    --query 'ETag' \
    --output text)

echo "   当前ETag: $CURRENT_ETAG"

# Base64编码函数代码
echo "📦 编码函数代码..."
if command -v base64 &> /dev/null; then
    FUNCTION_CODE=$(base64 -i "$SOURCE_FILE")
else
    echo "❌ base64 命令不可用"
    exit 1
fi

# 更新函数
echo "🔄 更新CloudFront函数..."
aws cloudfront update-function \
    --name "$FUNCTION_NAME" \
    --if-match "$CURRENT_ETAG" \
    --function-config Comment="Micro-frontend 404 redirect with version path support (simple string matching) - Deployed $(date)",Runtime=cloudfront-js-1.0 \
    --function-code "$FUNCTION_CODE" \
    --region "$REGION" \
    --profile "$PROFILE"

echo "✅ 函数更新成功"

# 获取更新后的ETag
echo "📝 获取更新后的函数版本..."
NEW_ETAG=$(aws cloudfront describe-function \
    --name "$FUNCTION_NAME" \
    --stage DEVELOPMENT \
    --region "$REGION" \
    --profile "$PROFILE" \
    --query 'ETag' \
    --output text)

echo "   新ETag: $NEW_ETAG"

# 发布函数到LIVE阶段
echo "🚀 发布函数到LIVE环境..."
aws cloudfront publish-function \
    --name "$FUNCTION_NAME" \
    --if-match "$NEW_ETAG" \
    --region "$REGION" \
    --profile "$PROFILE"

echo "✅ 函数发布成功"

# 获取函数ARN
echo "📋 获取函数信息..."
FUNCTION_ARN=$(aws cloudfront describe-function \
    --name "$FUNCTION_NAME" \
    --stage LIVE \
    --region "$REGION" \
    --profile "$PROFILE" \
    --query 'FunctionSummary.FunctionMetadata.FunctionARN' \
    --output text)

echo "   函数ARN: $FUNCTION_ARN"

echo ""
echo "🎉 简单字符串匹配方案部署完成!"
echo "========================================"
echo "✅ CloudFront Functions 已成功部署到 E28VDGJNMN007M"
echo "✅ 函数已发布到LIVE环境"
echo "✅ 使用简单字符串匹配逻辑"
echo ""
echo "📋 后续步骤:"
echo "1. 等待2-3分钟让更改生效"
echo "2. 运行测试脚本验证功能: ./test.sh dhdm34wda9xny.cloudfront.net"
echo "3. 监控CloudWatch日志确认运行状态"
echo ""
echo "🎯 核心功能:"
echo "   /aaa/66629fd8b285996a/v2.1.37 → /aaa/66629fd8b285996a/v2.1.37/index.html"
echo ""
echo "🔗 函数ARN: $FUNCTION_ARN"
echo "📊 监控日志: /aws/cloudfront/function/$FUNCTION_NAME"
echo ""
echo "⚠️  如需回滚，请运行: ./rollback.sh"
