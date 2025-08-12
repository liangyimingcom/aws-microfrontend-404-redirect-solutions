#!/bin/bash

# CloudFront Functions 回滚脚本
# 使用方法: ./rollback.sh

set -e

echo "🔄 CloudFront Functions 回滚到存档点"
echo "========================================"

# 设置变量
FUNCTION_NAME="micro-frontend-functions-rewrite"
REGION="us-east-1"
PROFILE="oversea1"
BACKUP_FILE="backup-current-function.js"

echo "📋 回滚配置:"
echo "   函数名称: $FUNCTION_NAME"
echo "   AWS区域: $REGION"
echo "   AWS配置: $PROFILE"
echo "   备份文件: $BACKUP_FILE"
echo ""

# 检查备份文件
if [ ! -f "$BACKUP_FILE" ]; then
    echo "❌ 找不到备份文件 $BACKUP_FILE"
    exit 1
fi

echo "🔍 检查当前函数状态..."

# 获取当前ETag
CURRENT_ETAG=$(aws cloudfront describe-function \
    --name "$FUNCTION_NAME" \
    --stage DEVELOPMENT \
    --region "$REGION" \
    --profile "$PROFILE" \
    --query 'ETag' \
    --output text)

echo "   当前ETag: $CURRENT_ETAG"

# Base64编码备份代码
echo "📦 编码备份代码..."
FUNCTION_CODE=$(base64 -i "$BACKUP_FILE")

# 更新函数为备份版本
echo "🔄 恢复函数到备份版本..."
aws cloudfront update-function \
    --name "$FUNCTION_NAME" \
    --if-match "$CURRENT_ETAG" \
    --function-config Comment="Restored to backup version",Runtime=cloudfront-js-1.0 \
    --function-code "$FUNCTION_CODE" \
    --region "$REGION" \
    --profile "$PROFILE"

echo "✅ 函数恢复成功"

# 获取更新后的ETag
NEW_ETAG=$(aws cloudfront describe-function \
    --name "$FUNCTION_NAME" \
    --stage DEVELOPMENT \
    --region "$REGION" \
    --profile "$PROFILE" \
    --query 'ETag' \
    --output text)

echo "   新ETag: $NEW_ETAG"

# 发布函数到LIVE阶段
echo "🚀 发布恢复的函数到LIVE环境..."
aws cloudfront publish-function \
    --name "$FUNCTION_NAME" \
    --if-match "$NEW_ETAG" \
    --region "$REGION" \
    --profile "$PROFILE"

echo "✅ 函数发布成功"

echo ""
echo "🎉 回滚完成!"
echo "========================================"
echo "✅ CloudFront Functions 已恢复到备份版本"
echo "✅ 函数已发布到LIVE环境"
echo ""
echo "📋 建议后续步骤:"
echo "1. 测试功能确认回滚成功"
echo "2. 检查CloudWatch日志确认运行状态"
echo "3. 清理缓存: aws cloudfront create-invalidation --distribution-id E28VDGJNMN007M --paths '/*'"
