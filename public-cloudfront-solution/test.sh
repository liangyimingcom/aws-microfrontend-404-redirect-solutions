#!/bin/bash

# CloudFront Functions 简单字符串匹配版本路径支持测试脚本
# 使用方法: ./test.sh your-domain.cloudfront.net

if [ $# -eq 0 ]; then
    echo "使用方法: $0 <cloudfront-domain>"
    echo "示例: $0 dhdm34wda9xny.cloudfront.net"
    exit 1
fi

DOMAIN=$1
BASE_URL="https://$DOMAIN"

echo "🧪 CloudFront Functions 简单字符串匹配版本路径支持测试"
echo "测试域名: $BASE_URL"
echo "========================================"

# 测试计数器
TOTAL_TESTS=0
PASSED_TESTS=0

# 测试函数
test_url() {
    local url=$1
    local expected_status=$2
    local description=$3
    
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    
    echo -n "[$TOTAL_TESTS] $description ... "
    
    # 发送请求并获取状态码和响应时间
    start_time=$(date +%s.%N)
    response=$(curl -s -o /dev/null -w "%{http_code}" "$url")
    end_time=$(date +%s.%N)
    
    # 计算响应时间
    response_time=$(echo "$end_time - $start_time" | bc -l)
    response_time_formatted=$(printf "%.2f" "$response_time")
    
    if [ "$response" = "$expected_status" ]; then
        echo "✅ PASS (${response_time_formatted}s)"
        PASSED_TESTS=$((PASSED_TESTS + 1))
    else
        echo "❌ FAIL (期望: $expected_status, 实际: $response, ${response_time_formatted}s)"
    fi
}

echo ""
echo "🔍 基础功能测试 (确保兼容性)"
echo "----------------------------------------"

# 基础功能测试 - 确保原有逻辑不变
test_url "$BASE_URL/" "200" "根路径访问"
test_url "$BASE_URL/aaa" "200" "子目录访问 (无斜杠)"
test_url "$BASE_URL/aaa/" "200" "子目录访问 (带斜杠)"
test_url "$BASE_URL/aaa/missing-page" "200" "子目录404重定向"

echo ""
echo "🆕 版本路径功能测试 (新增功能)"
echo "----------------------------------------"

# 版本路径测试 - 你的核心需求
test_url "$BASE_URL/aaa/66629fd8b285996a/v2.1.37" "200" "🎯 目标版本路径访问 (无斜杠)"
test_url "$BASE_URL/aaa/66629fd8b285996a/v2.1.37/" "200" "🎯 目标版本路径访问 (带斜杠)"
test_url "$BASE_URL/aaa/66629fd8b285996a/v2.1.37/some-page" "200" "🎯 目标版本路径404重定向"

# 其他版本格式测试
test_url "$BASE_URL/aaa/66629fd8b285996a/v1.0.0" "200" "三位版本号测试"
test_url "$BASE_URL/aaa/66629fd8b285996a/v1.0" "200" "两位版本号测试"
test_url "$BASE_URL/aaa/66629fd8b285996a/1.0.0" "200" "无v前缀版本号测试"

echo ""
echo "📁 静态资源测试 (确保不受影响)"
echo "----------------------------------------"

# 静态资源测试 - 这些应该直接返回，不被重定向
test_url "$BASE_URL/style.css" "404" "根级静态资源"
test_url "$BASE_URL/aaa/style.css" "404" "子目录静态资源"
test_url "$BASE_URL/aaa/66629fd8b285996a/v2.1.37/style.css" "404" "版本路径静态资源"

echo ""
echo "🎯 边界情况测试"
echo "----------------------------------------"

# 边界情况测试 - 确保非版本路径按原逻辑处理
test_url "$BASE_URL/aaa/66629fd8b285996a" "200" "二级路径访问"
test_url "$BASE_URL/aaa/66629fd8b285996a/not-version" "200" "非版本三级路径 (应走原逻辑)"
test_url "$BASE_URL/aaa/66629fd8b285996a/not-version/page" "200" "非版本多级路径 (应走原逻辑)"

echo ""
echo "📊 测试结果汇总"
echo "========================================"
echo "总测试数: $TOTAL_TESTS"
echo "通过测试: $PASSED_TESTS"
echo "失败测试: $((TOTAL_TESTS - PASSED_TESTS))"

if [ $PASSED_TESTS -eq $TOTAL_TESTS ]; then
    echo "🎉 所有测试通过! 成功率: 100%"
    echo ""
    echo "✅ 核心功能验证:"
    echo "   - 版本路径 /aaa/66629fd8b285996a/v2.1.37 正常工作"
    echo "   - 原有功能完全兼容"
    echo "   - 静态资源处理正确"
    exit 0
else
    success_rate=$(echo "scale=1; $PASSED_TESTS * 100 / $TOTAL_TESTS" | bc -l)
    echo "⚠️  部分测试失败! 成功率: ${success_rate}%"
    exit 1
fi
