# CoboNative

用 Swift + SwiftUI 从零写的第三方微博客户端（v0.1），接口走 `m.weibo.cn` 网页端
Cookie 会话，与 COBO（Kotlin 版）的网页登录路线一致：WKWebView 网页登录拿
Cookie，持久化到钥匙串；公开内容（热搜/搜索）用访客 Cookie。

## 功能（v0.1）

- 微博登录页（WKWebView），登录后提取 Cookie 持久化，可退出登录
- 信息流：关注流（container 102803），卡片含头像/昵称/时间/来源、正文富文本
  高亮（@、话题、链接）、九宫格配图、转发块、三项计数；下拉刷新 + 上拉加载
- 热搜页：访客身份可看，点词条进搜索结果
- 详情页：正文（含长文）+ 热门评论列表，分页加载
- 看图：全屏分页浏览
- 「我」页：登录账号昵称/头像/计数，退出登录

## 构建

GitHub Actions（macos-15）无签名构建：

```
xcodebuild -project CoboNative.xcodeproj -scheme CoboNative \
  -configuration Release -sdk iphoneos -arch arm64 \
  CODE_SIGNING_ALLOWED=NO ... build
```

产物为未签名 IPA（artifact `CoboNative-unsigned-ipa`），自行签名后安装。
要求 iOS 17.0+。纯 SwiftUI + Foundation，无第三方依赖。

## 说明

第三方客户端，与微博官方无关，仅个人使用。容器端接口需要的客户端私有签名
（s/i/cum）不在本项目范围内，因此全部请求走 m.weibo.cn 网页端。
