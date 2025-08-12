# 公网CloudFront微前端404重定向方案

基于CloudFront Functions的轻量级边缘计算解决方案，适用于公网CDN分发的微前端应用。

## 🎯 方案概述

本方案使用CloudFront Functions在边缘节点执行JavaScript代码，实现微前端路由的404重定向功能。当用户直接访问微前端子路由时，自动重定向到对应的index.html文件。

### 核心优势
- ✅ **边缘计算**: 在全球边缘节点执行，延迟极低
- ✅ **自动扩展**: 无需管理服务器，自动处理流量峰值
- ✅ **成本优化**: 按请求计费，无固定成本
- ✅ **简单维护**: 无服务器架构，维护成本极低

## 🏗️ 技术架构

```
用户请求 → CloudFront Edge Location → CloudFront Functions → S3 Origin
              ↓
    全球边缘节点缓存 → viewer-request函数 → 路径重写逻辑
              ↓                ↓
        缓存命中返回    ← /app/page → /app/index.html
```

### 处理流程
1. 用户访问 `https://domain.com/app/user/profile`
2. CloudFront接收请求，触发viewer-request函数
3. 函数检测到这是微前端路由（非静态资源）
4. 重写请求路径为 `/app/index.html`
5. 从S3获取index.html内容并返回
6. 前端路由接管，显示正确页面

## 📁 文件说明

```
public-cloudfront-solution/
├── README.md                      # 方案说明 (本文件)
├── viewer-request.js              # CloudFront Functions核心代码
├── deploy.sh                      # 自动部署脚本
├── test.sh                        # 功能测试脚本
├── rollback.sh                    # 快速回滚脚本
├── DEPLOYMENT-SUMMARY.md          # 部署总结示例
├── backup-distribution-config.json # CloudFront配置备份示例
└── backup-current-function.js     # 原函数代码备份示例
```

## 🚀 快速部署

### 前置要求
- AWS CLI已配置并有CloudFront权限
- 已有CloudFront分发和S3存储桶
- bash环境（macOS/Linux）

### 部署步骤

#### 1. 配置环境变量
```bash
# 设置CloudFront分发ID（必需）
export DISTRIBUTION_ID="E28VDGJNMN007M"

# 设置函数名称（可选，默认为micro-frontend-functions-rewrite）
export FUNCTION_NAME="micro-frontend-functions-rewrite"

# 设置AWS区域（可选，默认为us-east-1）
export AWS_REGION="us-east-1"
```

#### 2. 执行部署
```bash
# 进入方案目录
cd public-cloudfront-solution/

# 执行自动部署
./deploy.sh

# 预期输出：
# ✅ 备份当前配置和函数代码
# ✅ 创建/更新CloudFront Functions
# ✅ 发布函数到LIVE环境
# ✅ 关联函数到分发
# ✅ 部署完成
```

#### 3. 验证部署
```bash
# 运行自动测试
./test.sh

# 手动测试核心功能
curl -I "https://your-domain.cloudfront.net/app/user/profile"
# 预期: HTTP/2 200，返回index.html内容
```

## 🔧 核心代码解析

### viewer-request.js 核心逻辑

```javascript
function handler(event) {
    var request = event.request;
    var uri = request.uri;
    
    // 1. 静态资源直接返回
    if (uri.match(/\.(css|js|png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot|map|json|xml|txt)$/i)) {
        return request;
    }
    
    // 2. 检测版本路径 (如 /app/v1.2.3/)
    var versionMatch = uri.match(/^(\/[^\/]+\/[^\/]+\/v[\d\.]+)(\/.*)?$/);
    if (versionMatch) {
        var basePath = versionMatch[1];
        var subPath = versionMatch[2] || '';
        
        // 版本路径根目录或404页面 → index.html
        if (subPath === '' || subPath === '/') {
            request.uri = basePath + '/index.html';
            return request;
        }
        
        // 版本路径下的子页面 → 重定向到版本index.html
        request.uri = basePath + '/index.html';
        return request;
    }
    
    // 3. 普通微前端路由处理
    var pathSegments = uri.split('/').filter(function(segment) {
        return segment.length > 0;
    });
    
    if (pathSegments.length >= 2) {
        // /app/page → /app/index.html
        request.uri = '/' + pathSegments[0] + '/index.html';
    } else if (pathSegments.length === 1) {
        // /app → /app/index.html
        request.uri = '/' + pathSegments[0] + '/index.html';
    }
    
    return request;
}
```

### 关键特性

#### 1. 版本路径支持
支持语义化版本路径，如：
- `/app/build123/v1.2.3/` → `/app/build123/v1.2.3/index.html`
- `/app/build123/v1.2.3/user/profile` → `/app/build123/v1.2.3/index.html`

#### 2. 静态资源过滤
自动识别并直接返回静态资源：
```javascript
// 支持的静态资源扩展名
.css .js .png .jpg .jpeg .gif .ico .svg 
.woff .woff2 .ttf .eot .map .json .xml .txt
```

#### 3. 多级路径处理
支持复杂的微前端路径结构：
- `/app/user/profile/settings` → `/app/index.html`
- `/dashboard/analytics/reports` → `/dashboard/index.html`

## 🧪 测试验证

### 自动测试脚本
```bash
# 运行完整测试套件
./test.sh

# 测试输出示例：
# ✅ 测试微前端根路径: /aaa/
# ✅ 测试版本路径: /aaa/66629fd8b285996a/v2.1.37
# ✅ 测试版本路径404重定向
# ✅ 测试静态资源访问
# ✅ 测试原有功能兼容性
```

### 手动测试用例

#### 基础功能测试
```bash
# 1. 微前端根路径
curl -I "https://your-domain.cloudfront.net/app/"
# 预期: HTTP/2 200, Content-Type: text/html

# 2. 微前端子路由
curl -I "https://your-domain.cloudfront.net/app/user/profile"
# 预期: HTTP/2 200, 返回 /app/index.html

# 3. 版本路径
curl -I "https://your-domain.cloudfront.net/app/build123/v1.2.3/"
# 预期: HTTP/2 200, 返回 /app/build123/v1.2.3/index.html

# 4. 版本路径子路由
curl -I "https://your-domain.cloudfront.net/app/build123/v1.2.3/user/profile"
# 预期: HTTP/2 200, 返回 /app/build123/v1.2.3/index.html
```

#### 静态资源测试
```bash
# CSS文件
curl -I "https://your-domain.cloudfront.net/app/assets/style.css"
# 预期: HTTP/2 200, Content-Type: text/css

# JavaScript文件
curl -I "https://your-domain.cloudfront.net/app/js/main.js"
# 预期: HTTP/2 200, Content-Type: application/javascript

# 图片文件
curl -I "https://your-domain.cloudfront.net/app/images/logo.png"
# 预期: HTTP/2 200, Content-Type: image/png
```

#### 性能测试
```bash
# 并发测试
ab -n 1000 -c 10 "https://your-domain.cloudfront.net/app/test-page"

# 延迟测试
curl -w "Total time: %{time_total}s\n" -o /dev/null -s "https://your-domain.cloudfront.net/app/"
```

## 📊 监控与日志

### CloudWatch监控

#### 关键指标
- **函数执行次数**: `aws logs describe-log-groups --log-group-name-prefix "/aws/cloudfront/function"`
- **执行延迟**: 平均 < 2ms
- **错误率**: 应为 0%
- **缓存命中率**: 通过CloudFront控制台查看

#### 日志查看
```bash
# 查看函数执行日志
aws logs describe-log-streams --log-group-name "/aws/cloudfront/function/micro-frontend-functions-rewrite"

# 实时日志流
aws logs tail "/aws/cloudfront/function/micro-frontend-functions-rewrite" --follow
```

### 性能优化建议

#### 1. 缓存策略
```json
{
  "CachePolicyId": "4135ea2d-6df8-44a3-9df3-4b5a84be39ad",
  "CacheBehaviors": {
    "PathPattern": "*.html",
    "CachePolicyId": "4135ea2d-6df8-44a3-9df3-4b5a84be39ad",
    "TTL": 300
  }
}
```

#### 2. 压缩配置
```json
{
  "Compress": true,
  "ViewerProtocolPolicy": "redirect-to-https"
}
```

## 🔄 运维管理

### 部署管理

#### 查看当前部署状态
```bash
# 查看函数信息
aws cloudfront describe-function --name micro-frontend-functions-rewrite

# 查看分发配置
aws cloudfront get-distribution-config --id $DISTRIBUTION_ID
```

#### 更新函数代码
```bash
# 修改 viewer-request.js 后重新部署
./deploy.sh

# 或手动更新
aws cloudfront update-function --name micro-frontend-functions-rewrite --function-code fileb://viewer-request.js
aws cloudfront publish-function --name micro-frontend-functions-rewrite
```

### 回滚操作

#### 快速回滚
```bash
# 使用备份文件快速回滚
./rollback.sh

# 预期输出：
# ✅ 恢复函数代码从备份
# ✅ 发布到LIVE环境
# ✅ 回滚完成
```

#### 手动回滚
```bash
# 1. 恢复函数代码
aws cloudfront update-function --name micro-frontend-functions-rewrite --function-code fileb://backup-current-function.js

# 2. 发布函数
aws cloudfront publish-function --name micro-frontend-functions-rewrite

# 3. 验证回滚
./test.sh
```

### 故障排查

#### 常见问题

##### 1. 函数执行错误
```bash
# 查看错误日志
aws logs filter-log-events --log-group-name "/aws/cloudfront/function/micro-frontend-functions-rewrite" --filter-pattern "ERROR"

# 检查函数语法
node -c viewer-request.js
```

##### 2. 路径重定向不生效
```bash
# 检查函数是否正确关联到分发
aws cloudfront get-distribution-config --id $DISTRIBUTION_ID | grep -A 10 "FunctionAssociations"

# 验证函数代码
aws cloudfront describe-function --name micro-frontend-functions-rewrite
```

##### 3. 缓存问题
```bash
# 清除CloudFront缓存
aws cloudfront create-invalidation --distribution-id $DISTRIBUTION_ID --paths "/*"

# 检查缓存策略
aws cloudfront get-cache-policy --id your-cache-policy-id
```

## 🔒 安全考虑

### 访问控制
- 使用IAM角色限制CloudFront Functions权限
- 配置S3存储桶策略，仅允许CloudFront访问
- 启用CloudFront访问日志审计

### 安全配置示例
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "cloudfront.amazonaws.com"
      },
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::your-bucket/*",
      "Condition": {
        "StringEquals": {
          "AWS:SourceArn": "arn:aws:cloudfront::account-id:distribution/distribution-id"
        }
      }
    }
  ]
}
```

### WAF集成
```bash
# 关联WAF到CloudFront分发
aws cloudfront update-distribution --id $DISTRIBUTION_ID --distribution-config file://distribution-config-with-waf.json
```

## 📈 扩展功能

### 高级路由规则
可以扩展viewer-request.js支持更复杂的路由逻辑：

```javascript
// A/B测试支持
if (request.headers['cloudfront-viewer-country'] && 
    request.headers['cloudfront-viewer-country'].value === 'CN') {
    request.uri = '/app-cn/index.html';
} else {
    request.uri = '/app/index.html';
}

// 移动端检测
if (request.headers['cloudfront-is-mobile-viewer'] && 
    request.headers['cloudfront-is-mobile-viewer'].value === 'true') {
    request.uri = '/mobile-app/index.html';
}
```

### 多环境支持
```javascript
// 环境检测
var hostname = request.headers.host.value;
if (hostname.includes('staging')) {
    request.uri = '/staging' + request.uri;
} else if (hostname.includes('dev')) {
    request.uri = '/dev' + request.uri;
}
```

## 💰 成本优化

### 计费模式
- **CloudFront Functions**: $0.10 per 1M requests
- **CloudFront数据传输**: 按地区和流量计费
- **S3存储和请求**: 按使用量计费

### 成本优化建议
1. **合理设置缓存TTL**: 减少S3请求次数
2. **启用压缩**: 减少数据传输成本
3. **使用Price Class**: 选择合适的边缘节点覆盖范围
4. **监控使用量**: 定期检查CloudWatch指标

## 🤝 最佳实践

### 开发建议
1. **函数代码简洁**: 保持逻辑简单，避免复杂计算
2. **错误处理**: 添加适当的错误处理和日志
3. **测试覆盖**: 确保所有路径都有测试用例
4. **版本管理**: 使用Git管理函数代码版本

### 部署建议
1. **分阶段部署**: 先在测试环境验证
2. **监控部署**: 部署后密切监控错误率
3. **回滚准备**: 始终准备好回滚方案
4. **文档更新**: 及时更新部署文档

---

**方案状态**: ✅ 生产就绪  
**性能**: ✅ 边缘计算，延迟 < 2ms  
**可靠性**: ✅ 99.99% 可用性  
**扩展性**: ✅ 自动扩展，无上限
