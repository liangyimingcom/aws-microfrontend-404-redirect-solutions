# AWS上的微前端404重定向代码方案

本项目提供了两套完整的AWS微前端404重定向解决方案，分别适用于公网和内网环境。

## 🎯 项目概述

微前端架构中，当用户直接访问子应用路由时，需要将404请求重定向到对应的index.html文件。本项目提供了两种不同的技术实现方案：

- **公网方案**: 基于CloudFront Functions的轻量级边缘计算解决方案
- **内网方案**: 基于Nginx + Flask的代理服务解决方案

## 📁 项目结构

```
aws-microfrontend-404-redirect-solutions/
├── README.md                           # 项目总览 (本文件)
├── public-cloudfront-solution/         # 公网CloudFront方案
│   ├── README.md                      # 方案说明
│   ├── viewer-request.js              # CloudFront Functions代码
│   ├── deploy.sh                      # 部署脚本
│   ├── test.sh                        # 测试脚本
│   ├── rollback.sh                    # 回滚脚本
│   └── DEPLOYMENT-SUMMARY.md          # 部署总结
└── private-nginx-solution/             # 内网Nginx方案
    ├── README.md                      # 方案说明
    ├── s3-proxy-fixed-complete.py     # Flask应用代码
    ├── s3-proxy-nginx.conf            # Nginx配置
    ├── quick_deploy.sh                # 快速部署脚本
    ├── verification_script.sh         # 验证脚本
    ├── rollback.sh                    # 回滚脚本
    └── Complete_Production_Implementation_Guide.md  # 完整实施指导
```

## 🚀 方案对比

| 特性 | 公网CloudFront方案 | 内网Nginx方案 |
|------|-------------------|---------------|
| **适用场景** | 公网CDN分发 | 内网私有部署 |
| **技术栈** | CloudFront Functions | Nginx + Flask + Python |
| **部署复杂度** | 简单 | 中等 |
| **性能** | 边缘计算，延迟极低 | 代理转发，延迟较低 |
| **成本** | 按请求计费 | 服务器成本 |
| **扩展性** | 自动扩展 | 需手动扩展 |
| **维护成本** | 低 | 中等 |

## 🎯 核心功能

### 共同功能
- ✅ 微前端404重定向到index.html
- ✅ 支持多级子目录结构
- ✅ 版本路径支持 (如 `/app/v1.2.3/`)
- ✅ 静态资源直接访问
- ✅ 中文文件名支持
- ✅ 完整的部署和回滚工具

### 公网方案特有功能
- ✅ 全球边缘节点分发
- ✅ 自动缓存优化
- ✅ HTTPS自动支持
- ✅ 实时日志监控

### 内网方案特有功能
- ✅ 完全私有化部署
- ✅ 自定义响应头控制
- ✅ 灵活的代理规则
- ✅ 本地缓存控制

## 🛠️ 快速开始

### 选择合适的方案

#### 选择公网CloudFront方案，如果你需要：
- 面向公网用户的微前端应用
- 全球CDN加速分发
- 最小化运维成本
- 自动扩展能力

#### 选择内网Nginx方案，如果你需要：
- 企业内网私有部署
- 完全控制代理逻辑
- 自定义安全策略
- 本地化数据处理

### 部署步骤

#### 公网方案部署
```bash
cd public-cloudfront-solution/
# 配置AWS CLI和CloudFront分发ID
export DISTRIBUTION_ID="your-distribution-id"
# 执行部署
./deploy.sh
# 运行测试
./test.sh
```

#### 内网方案部署
```bash
cd private-nginx-solution/
# 配置环境变量
export S3_BUCKET='your-bucket-name'
export AWS_REGION='your-region'
# 快速部署
sudo ./quick_deploy.sh
# 运行验证
./verification_script.sh your-domain.com
```

## 📊 技术架构

### 公网CloudFront方案架构
```
用户请求 → CloudFront Edge → CloudFront Functions → S3 Origin
                ↓
        路径重写逻辑 (viewer-request)
                ↓
        /app/page → /app/index.html
```

### 内网Nginx方案架构
```
用户请求 → Nginx → Flask应用 → S3 API
            ↓         ↓
        代理转发   路径重写逻辑
            ↓         ↓
        响应头处理  中文编码处理
```

## 🔧 配置说明

### 环境要求

#### 公网方案
- AWS CLI 配置
- CloudFront分发权限
- S3存储桶访问权限

#### 内网方案
- Amazon Linux 2023 或兼容系统
- Python 3.x + Flask + Boto3
- Nginx 1.28.0+
- sudo权限

### 关键配置参数

#### 公网方案
- `DISTRIBUTION_ID`: CloudFront分发ID
- `FUNCTION_NAME`: CloudFront Functions名称
- `S3_BUCKET`: S3存储桶名称

#### 内网方案
- `S3_BUCKET`: S3存储桶名称
- `AWS_REGION`: AWS区域
- `NGINX_CONFIG`: Nginx配置文件路径
- `FLASK_PORT`: Flask应用端口

## 🧪 测试验证

### 功能测试用例

#### 基础重定向测试
```bash
# 测试微前端路由重定向
curl -I "https://your-domain/app/user/profile"
# 预期: 重定向到 /app/index.html，返回200

# 测试版本路径
curl -I "https://your-domain/app/v1.2.3/user/profile"  
# 预期: 重定向到 /app/v1.2.3/index.html，返回200

# 测试静态资源
curl -I "https://your-domain/app/assets/style.css"
# 预期: 直接返回CSS文件，返回200
```

#### 中文文件名测试
```bash
# 测试中文文件名访问
curl -I "https://your-domain/app/img/说明.svg"
# 预期: 正确返回SVG文件，返回200
```

### 性能测试
```bash
# 并发测试
ab -n 1000 -c 10 "https://your-domain/app/test-page"

# 延迟测试  
curl -w "@curl-format.txt" -o /dev/null -s "https://your-domain/app/"
```

## 🔄 运维管理

### 监控指标

#### 公网方案监控
- CloudFront请求数量和错误率
- CloudFront Functions执行次数和延迟
- S3访问日志和错误日志
- 缓存命中率

#### 内网方案监控
- Nginx访问日志和错误率
- Flask应用响应时间和错误率
- 系统资源使用率
- S3 API调用统计

### 日志位置

#### 公网方案
- CloudFront访问日志: S3存储桶
- CloudFront Functions日志: CloudWatch Logs
- 实时日志: CloudFront实时日志

#### 内网方案
- Nginx访问日志: `/var/log/nginx/s3-proxy-access.log`
- Nginx错误日志: `/var/log/nginx/s3-proxy-error.log`
- Flask应用日志: `journalctl -u s3-proxy.service`

### 故障排查

#### 常见问题
1. **404错误未重定向**
   - 检查路径匹配规则
   - 验证函数/代理配置
   - 查看错误日志

2. **中文文件名访问失败**
   - 检查URL编码处理
   - 验证字符集配置
   - 测试编码转换

3. **性能问题**
   - 检查缓存配置
   - 监控资源使用
   - 优化代理规则

## 🔒 安全考虑

### 公网方案安全
- CloudFront WAF集成
- S3存储桶访问控制
- HTTPS强制使用
- 访问日志审计

### 内网方案安全
- 网络访问控制
- 服务权限最小化
- 日志审计和监控
- 定期安全更新

## 📈 扩展建议

### 功能扩展
- 多环境配置支持
- 动态路由规则
- A/B测试支持
- 用户访问统计

### 性能优化
- 缓存策略优化
- 压缩算法配置
- 连接池优化
- 负载均衡配置

## 🤝 贡献指南

### 开发环境设置
```bash
# 克隆项目
git clone https://github.com/your-username/aws-microfrontend-404-redirect-solutions.git

# 进入项目目录
cd aws-microfrontend-404-redirect-solutions

# 选择方案进行开发
cd public-cloudfront-solution/  # 或 private-nginx-solution/
```

### 提交规范
- 功能开发: `feat: 添加新功能描述`
- 问题修复: `fix: 修复问题描述`
- 文档更新: `docs: 更新文档描述`
- 性能优化: `perf: 性能优化描述`

## 📞 支持与反馈

### 技术支持
- 创建Issue: [GitHub Issues](https://github.com/your-username/aws-microfrontend-404-redirect-solutions/issues)
- 功能请求: [Feature Requests](https://github.com/your-username/aws-microfrontend-404-redirect-solutions/discussions)
- 安全问题: security@your-domain.com

### 文档信息
- **版本**: 1.0.0
- **创建日期**: 2025-08-12
- **最后更新**: 2025-08-12
- **维护状态**: 积极维护

## 📄 许可证

本项目采用 MIT 许可证 - 查看 [LICENSE](LICENSE) 文件了解详情。

## 🙏 致谢

感谢所有为本项目做出贡献的开发者和测试人员。

---

**项目状态**: ✅ 生产就绪  
**测试覆盖**: ✅ 完整验证  
**文档完整**: ✅ 详细说明  
**社区支持**: ✅ 积极维护
