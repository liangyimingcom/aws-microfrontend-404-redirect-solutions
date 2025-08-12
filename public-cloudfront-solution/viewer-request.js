function handler(event) {
    var request = event.request;
    var uri = request.uri;
    
    console.log('CloudFront Functions - Processing URI:', uri);
    
    try {
        // URL解码处理中文字符
        var decodedUri;
        try {
            decodedUri = decodeURIComponent(uri);
        } catch (decodeError) {
            console.log('URI decode failed, using original:', uri);
            decodedUri = uri;
        }
        
        // 解析路径获取子目录
        var pathParts = decodedUri.split('/').filter(function(part) { 
            return part.length > 0; 
        });
        var subdirectory = pathParts.length > 0 ? pathParts[0] : null;
        
        // 静态资源扩展名列表
        var staticExtensions = [
            '.html', '.htm', '.css', '.scss', '.sass', '.less',
            '.js', '.mjs', '.jsx', '.ts', '.tsx',
            '.png', '.jpg', '.jpeg', '.gif', '.svg', '.ico', '.webp', '.bmp',
            '.woff', '.woff2', '.ttf', '.otf', '.eot',
            '.pdf', '.txt', '.doc', '.docx', '.xls', '.xlsx', '.ppt', '.pptx',
            '.json', '.xml', '.csv', '.yaml', '.yml',
            '.mp4', '.mp3', '.avi', '.mov', '.wmv', '.flv', '.webm', '.ogg',
            '.zip', '.tar', '.gz', '.rar', '.7z',
            '.map', '.manifest', '.webmanifest'
        ];
        
        // 检查是否为静态资源
        var isStaticResource = staticExtensions.some(function(ext) {
            return decodedUri.toLowerCase().endsWith(ext);
        });
        
        if (isStaticResource) {
            return request;
        }
        
        // 版本号检测函数
        function hasVersionInPath(path) {
            // 匹配路径中的版本号格式: /aaa/66629fd8b285996a/v2.1.37 或 /aaa/66629fd8b285996a/v2.1.37/xxx
            var versionPattern = /\/[^\/]+\/[^\/]+\/v?\d+(\.\d+){0,2}(\/|$)/;
            return versionPattern.test(path);
        }
        
        // 提取版本路径前缀
        function getVersionPrefix(path) {
            // 提取到版本号为止的路径: /aaa/66629fd8b285996a/v2.1.37
            var match = path.match(/^(\/[^\/]+\/[^\/]+\/v?\d+(\.\d+){0,2})/);
            return match ? match[1] : null;
        }
        
        // URI重写逻辑 - 保持原有的简单字符串匹配方式
        if (subdirectory) {
            // 检查是否为版本路径
            if (hasVersionInPath(decodedUri)) {
                var versionPrefix = getVersionPrefix(decodedUri);
                if (versionPrefix) {
                    // 版本路径重定向到对应的index.html
                    if (decodedUri === versionPrefix || decodedUri === versionPrefix + '/') {
                        // 直接访问版本路径: /aaa/66629fd8b285996a/v2.1.37 → /aaa/66629fd8b285996a/v2.1.37/index.html
                        request.uri = encodeURI(versionPrefix + '/index.html');
                        console.log('Version path access rewritten to:', request.uri);
                    } else if (decodedUri.startsWith(versionPrefix + '/') && !isStaticResource) {
                        // 版本路径下的404: /aaa/66629fd8b285996a/v2.1.37/some-page → /aaa/66629fd8b285996a/v2.1.37/index.html
                        request.uri = encodeURI(versionPrefix + '/index.html');
                        console.log('Version path 404 rewritten to:', request.uri);
                    }
                }
            } else {
                // 原有的子目录逻辑保持不变
                if (decodedUri === '/' + subdirectory || decodedUri === '/' + subdirectory + '/') {
                    request.uri = '/' + encodeURIComponent(subdirectory) + '/index.html';
                    console.log('Subdirectory access rewritten to:', request.uri);
                } else if (decodedUri.startsWith('/' + subdirectory + '/') && !isStaticResource) {
                    request.uri = '/' + encodeURIComponent(subdirectory) + '/index.html';
                    console.log('Subdirectory 404 rewritten to:', request.uri);
                }
            }
        } else if (decodedUri !== '/' && !isStaticResource) {
            request.uri = '/index.html';
            console.log('Root 404 rewritten to:', request.uri);
        }
        
    } catch (error) {
        console.log('Error processing URI:', error.toString());
    }
    
    return request;
}
