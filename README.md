# 密匣 · MiXia

一款在 Mac 本地管理账号、密码和模型 API Key 的工具。用一张表搜索、查看和复制凭据，无需注册，也无需配置服务器。

**[下载 macOS 安装包](https://github.com/Saa633/MiXia/releases/download/v1.5.4/MiXia-1.5.4-macOS-universal.pkg)** · [查看发行说明和校验文件](https://github.com/Saa633/MiXia/releases/latest) · [从源码构建](#从源码构建) · [非商业许可](LICENSE)

![密匣的全部记录界面，使用虚构的演示数据](docs/accounts.png)

## 安装

支持 macOS 14 及以上版本，安装包同时包含 Apple 芯片和 Intel 版本。使用 Touch ID 需要支持该功能并已录入指纹的 Mac。

1. 从 [Releases](https://github.com/Saa633/MiXia/releases) 的 **Assets** 下载以 .pkg 结尾的文件。源码压缩包供开发者使用。
2. 运行安装器。在访达中按 ⇧⌘H，打开个人文件夹下的「应用程序」，启动「密匣」。
3. 第一次使用时设置独立的长主密码，至少 12 个字符。请妥善保管，密匣没有在线找回服务。升级用户可继续使用原密码库。

当前版本使用本机构建签名，安装包没有 Developer ID 签名，也未经过 Apple 公证。macOS 可能阻止安装。请核实来源并阅读 [Apple 关于安全打开应用的说明](https://support.apple.com/zh-cn/102445)。可自行审查源码并构建。

<details>
<summary>核对 1.5.4 安装包</summary>

将安装包和同名的 .sha256 文件下载到同一个目录，在该目录的终端中运行

~~~sh
shasum -a 256 -c MiXia-1.5.4-macOS-universal.pkg.sha256
~~~

成功时输出 OK。若校验失败，请勿安装。校验值可用于检查文件是否一致，无法证明发布者身份。

</details>

## 使用

| 操作 | 方法 |
| --- | --- |
| 添加记录 | ⌘N 添加账号，⇧⌘N 添加模型 API Key。可选择已有分类或新建分类。 |
| 快速查找 | ⌘F 按服务、账号、项目或模型 ID 搜索。搜索不匹配密码、API Key 和备注原文。 |
| 查看与复制 | 点击眼睛短暂显示明文，直接点击复制图标即可复制，无需先展开。 |
| 锁定与解锁 | ⌘L 立即锁定。启用 Touch ID 后可按 ⌘T 解锁，主密码入口始终保留。 |
| 备份 | 在左下角齿轮菜单中选择「备份密码库」，将加密备份另存至离线介质。 |

模型密钥支持服务商、密钥名称、Base URL、接口格式、模型列表、项目和环境。密匣只保存配置，不会调用模型接口或验证密钥。请将密钥粘贴到专用字段，避免把秘密写进会在列表中显示的名称或地址。

![密匣的模型密钥界面，所有记录均为虚构示例](docs/model-keys.png)

## 数据保护

- 密码库位于当前用户的 ~/Library/Application Support/MiXia/Accounts.mixia。所有记录字段采用 AES-256-GCM 认证加密。主密码通过 PBKDF2-HMAC-SHA256 及 32 字节随机盐派生密钥，迭代 60 万次。
- 在「安全设置」启用 Touch ID 后，密匣借助这台 Mac 的安全隔区解锁。已录入的指纹都可能用于授权。修改主密码或增删指纹后，需要重新设置 Touch ID。
- 默认切换应用时锁定。复制的内容默认在 10 秒后清除，可在安全设置中修改。其他程序已读取或记录的副本无法撤回。
- 改主密码不会更新历史备份。恢复时需要备份当时的主密码。请保留可验证的离线备份，勿将同一台 Mac 上的多个副本当作唯一保障。

详细限制和报告问题的注意事项见 [安全说明](SECURITY.md)。本项目未经独立安全审计，无法防止已控制当前用户会话的恶意程序。

## 从源码构建

需要安装 Swift 6 和 macOS SDK 的 Mac。可使用相应版本的 Xcode 或 Command Line Tools。项目使用 SwiftUI、AppKit、CommonCrypto 和 CryptoKit，无需安装第三方依赖。

~~~sh
git clone https://github.com/Saa633/MiXia.git
cd MiXia
./build.sh
./test.sh
~~~

构建脚本在仓库根目录生成适用于本机架构的「密匣.app」，不会替换已安装的应用。测试使用临时文件、虚构样例和独立剪贴板。界面预览输出到 build 目录。

**准备二次开发时请注意**，运行自行编译的应用会访问当前 macOS 用户的正式密码库。请使用独立的 macOS 测试用户，或通过测试代码传入临时文件路径。参见 [开发指南](CONTRIBUTING.md)。

## 许可

© 2026 Saa。源码公开，**仅允许非商业使用、二次开发和免费分享**。分发时须保留版权声明并附上[完整许可协议](LICENSE)，修改版需标明改动。商业使用需事先取得单独的书面授权。
