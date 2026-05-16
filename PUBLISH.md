# 把 `omnivideo_sdk` 发布到 pub.dev

## 前置条件

1. 装好 Dart SDK（macOS: `brew install dart-sdk`，或装 Flutter 自带）。
2. 在 <https://pub.dev/> 用 Google 账号登录（pub.dev 不支持邮箱注册，只能用 Google OAuth）。
3. 在 <https://pub.dev/my-publishers> 申请一个 **publisher** 比如 `omnivideo.net`（可选但推荐，能让所有人看到带「verified publisher」标签）—— 申请时会让你证明域名所有权（在 DNS 加一条 TXT 记录）。
   - 不申请也行，那包的 owner 就是你的 Google 邮箱。
4. 包名 `omnivideo_sdk` 必须没被人占用。检查 <https://pub.dev/packages/omnivideo_sdk>。

## 一次性 OAuth 登录

pub.dev 不发独立的 API token，它走 Google OAuth。本地操作一次：

```bash
cd dart
dart pub login
```

会打开浏览器要求授权 Google 账号。授权后凭证保存到 `~/.config/dart/pub-credentials.json`。

## 发布步骤

```bash
dart pub get               # 拉依赖
dart analyze               # 静态分析(pub.dev 会扣分)
dart pub publish --dry-run # 预览要上传的内容
dart pub publish           # 真正发布,会让你二次确认 y
```

## 自动化发布

pub.dev 的免交互发布需要其中一个：

**方式 A（最简单）**：把本地 `~/.config/dart/pub-credentials.json` 的内容存到 CI 的环境变量。我们的 `auto-publish.sh` 已经支持这种 —— 把整个 JSON 文件内容作为 `PUB_CREDENTIALS_JSON` 写到 `.env`，脚本会自动还原成文件后再 publish。

**方式 B**：用 pub.dev 的 **Automated publishing**（OIDC + GitHub Actions），需要在包页面 Admin 里配置 trusted publisher。一次性配置后，从 GitHub Action 触发的 publish 自动通过。这种是官方推荐的 CI 路径。

## 后续版本升级

修改 `pubspec.yaml` 的 `version`，更新 `CHANGELOG.md`，重新 `dart pub publish`。已发版本不能覆盖。
