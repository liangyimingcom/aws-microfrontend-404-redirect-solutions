# 贡献指南

感谢您对AWS微前端404重定向解决方案项目的关注！我们欢迎各种形式的贡献。

## 🤝 如何贡献

### 报告问题
- 使用GitHub Issues报告bug
- 提供详细的问题描述和复现步骤
- 包含相关的日志和错误信息
- 说明您的环境配置（操作系统、AWS区域等）

### 功能请求
- 在GitHub Discussions中讨论新功能想法
- 详细描述功能需求和使用场景
- 考虑向后兼容性和性能影响

### 代码贡献

#### 开发环境设置
```bash
# 1. Fork并克隆项目
git clone https://github.com/your-username/aws-microfrontend-404-redirect-solutions.git
cd aws-microfrontend-404-redirect-solutions

# 2. 创建功能分支
git checkout -b feature/your-feature-name

# 3. 进行开发
# 公网方案开发
cd public-cloudfront-solution/

# 内网方案开发  
cd private-nginx-solution/
```

#### 代码规范

##### JavaScript (CloudFront Functions)
- 使用ES5语法（CloudFront Functions限制）
- 函数名使用camelCase
- 添加详细注释说明逻辑
- 保持代码简洁，避免复杂计算

```javascript
// 好的示例
function handleVersionPath(uri) {
    // 检测版本路径格式: /app/build/v1.2.3
    var versionMatch = uri.match(/^(\/[^\/]+\/[^\/]+\/v[\d\.]+)(\/.*)?$/);
    if (versionMatch) {
        var basePath = versionMatch[1];
        return basePath + '/index.html';
    }
    return null;
}
```

##### Python (Flask应用)
- 遵循PEP 8代码规范
- 使用类型提示（Python 3.6+）
- 添加docstring文档
- 使用有意义的变量名

```python
def safe_header_value(value: str) -> str:
    """
    安全处理HTTP响应头值，解决中文字符编码问题
    
    Args:
        value: 原始字符串值
        
    Returns:
        URL编码后的安全字符串
    """
    if isinstance(value, str):
        return urllib.parse.quote(value, safe='')
    return str(value)
```

##### Bash脚本
- 使用`#!/bin/bash`开头
- 添加错误处理`set -e`
- 使用有意义的变量名
- 添加注释说明关键步骤

```bash
#!/bin/bash
set -e

# 检查必需的环境变量
check_environment() {
    if [[ -z "$DISTRIBUTION_ID" ]]; then
        echo "错误: 请设置DISTRIBUTION_ID环境变量"
        exit 1
    fi
}
```

#### 测试要求

##### 功能测试
- 为新功能添加相应的测试用例
- 确保所有现有测试通过
- 测试边界条件和错误情况

```bash
# 公网方案测试
cd public-cloudfront-solution/
./test.sh

# 内网方案测试
cd private-nginx-solution/
./verification_script.sh localhost
```

##### 性能测试
- 对性能敏感的修改需要进行基准测试
- 确保修改不会显著影响响应时间
- 测试高并发场景

```bash
# 并发测试示例
ab -n 1000 -c 10 "http://your-domain/app/test-page"
```

#### 提交规范

##### 提交信息格式
```
<type>(<scope>): <subject>

<body>

<footer>
```

##### 类型说明
- `feat`: 新功能
- `fix`: 问题修复
- `docs`: 文档更新
- `style`: 代码格式调整
- `refactor`: 代码重构
- `perf`: 性能优化
- `test`: 测试相关
- `chore`: 构建过程或辅助工具的变动

##### 示例
```
feat(cloudfront): 添加A/B测试路由支持

- 新增基于地理位置的路由分发
- 支持通过CloudFront-Viewer-Country头部检测
- 添加相应的测试用例

Closes #123
```

#### Pull Request流程

1. **创建PR前检查**
   - [ ] 代码遵循项目规范
   - [ ] 添加了必要的测试
   - [ ] 更新了相关文档
   - [ ] 所有测试通过

2. **PR描述模板**
```markdown
## 变更说明
简要描述此PR的目的和内容

## 变更类型
- [ ] 新功能
- [ ] 问题修复
- [ ] 文档更新
- [ ] 性能优化
- [ ] 其他

## 测试
- [ ] 单元测试通过
- [ ] 集成测试通过
- [ ] 手动测试完成

## 检查清单
- [ ] 代码遵循项目规范
- [ ] 添加了必要的注释
- [ ] 更新了相关文档
- [ ] 考虑了向后兼容性

## 相关Issue
Closes #issue_number
```

3. **代码审查**
   - 至少需要一个维护者的审查
   - 解决所有审查意见
   - 确保CI/CD检查通过

## 📋 开发指南

### 项目结构理解
```
aws-microfrontend-404-redirect-solutions/
├── public-cloudfront-solution/     # 公网方案
│   ├── viewer-request.js          # 核心逻辑
│   ├── deploy.sh                  # 部署脚本
│   └── test.sh                    # 测试脚本
└── private-nginx-solution/         # 内网方案
    ├── s3-proxy-fixed-complete.py # Flask应用
    ├── s3-proxy-nginx.conf        # Nginx配置
    └── quick_deploy.sh            # 部署脚本
```

### 添加新功能

#### 公网方案新功能
1. 修改`viewer-request.js`中的逻辑
2. 更新`test.sh`添加测试用例
3. 更新文档说明新功能
4. 测试部署流程

#### 内网方案新功能
1. 修改Flask应用逻辑
2. 更新Nginx配置（如需要）
3. 更新验证脚本
4. 测试完整部署流程

### 调试技巧

#### CloudFront Functions调试
```bash
# 查看函数日志
aws logs tail "/aws/cloudfront/function/your-function-name" --follow

# 测试函数代码
node -e "
const fs = require('fs');
const code = fs.readFileSync('viewer-request.js', 'utf8');
// 添加测试逻辑
"
```

#### Flask应用调试
```bash
# 本地运行Flask应用
export S3_BUCKET='your-bucket'
export AWS_REGION='us-east-1'
python3 s3-proxy-fixed-complete.py

# 查看详细日志
sudo journalctl -u s3-proxy.service -f
```

## 🔍 代码审查标准

### 功能性
- [ ] 代码实现了预期功能
- [ ] 处理了边界条件
- [ ] 错误处理完善
- [ ] 性能影响可接受

### 可维护性
- [ ] 代码结构清晰
- [ ] 变量命名有意义
- [ ] 注释充分且准确
- [ ] 遵循项目规范

### 安全性
- [ ] 输入验证充分
- [ ] 没有硬编码敏感信息
- [ ] 遵循安全最佳实践
- [ ] 权限控制合理

### 兼容性
- [ ] 向后兼容
- [ ] 跨平台兼容
- [ ] 依赖版本合理
- [ ] 配置迁移考虑

## 🚀 发布流程

### 版本号规范
遵循语义化版本控制 (SemVer):
- `MAJOR.MINOR.PATCH`
- `1.0.0` → `1.0.1` (补丁)
- `1.0.0` → `1.1.0` (新功能)
- `1.0.0` → `2.0.0` (破坏性变更)

### 发布检查清单
- [ ] 所有测试通过
- [ ] 文档已更新
- [ ] 变更日志已更新
- [ ] 版本号已更新
- [ ] 标签已创建

## 📞 获取帮助

### 联系方式
- **GitHub Issues**: 技术问题和bug报告
- **GitHub Discussions**: 功能讨论和问答
- **Email**: maintainer@your-domain.com

### 资源链接
- [AWS CloudFront Functions文档](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cloudfront-functions.html)
- [Flask文档](https://flask.palletsprojects.com/)
- [Nginx文档](https://nginx.org/en/docs/)

## 🙏 致谢

感谢所有贡献者的努力！您的贡献让这个项目变得更好。

### 贡献者列表
- 维护者: [您的姓名]
- 贡献者: [其他贡献者]

---

再次感谢您的贡献！如果有任何问题，请随时联系我们。
