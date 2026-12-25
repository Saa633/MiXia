# 二次开发指南

修改前请阅读 [非商业许可](LICENSE) 和 [安全说明](SECURITY.md)。商业用途需事先获得书面授权。

## 本地开发

1. 在有 Swift 6 和 macOS SDK 的 Mac 上克隆项目。
2. 运行 ./build.sh 编译本机版本，再运行 ./test.sh 执行回归测试并生成演示预览。界面测试需要图形桌面会话。
3. 在独立 macOS 用户下运行图形应用。仅修改 App 的 Bundle ID 无法隔离密码库，实际访问路径由 Vault.localFile 决定。

## 代码入口

| 目录或文件 | 职责 |
| --- | --- |
| Sources/App.swift、Session.swift | 窗口生命周期、自动锁定、剪贴板和编辑会话 |
| Sources/Vault.swift、TouchID.swift | 加密存储、主密码与设备解锁 |
| Sources/BackupShelf.swift、Trial.swift | 本机备份管理和历史版本兼容 |
| Sources/AccountList.swift、ModelKeyEditor.swift | 表格、账号和模型密钥编辑 |
| Sources/Glass.swift、Resources/Dials | 外观和主题资源 |
| Tests/Fixtures | 仅含虚构内容的历史格式样例，供兼容性测试使用 |

## 提交修改

- 请用虚构数据编写测试，不要提交自己的密码库、设备凭据或本机备份。
- 涉及数据格式的修改请同时验证旧版读取、保存后重新打开、错误主密码、备份恢复及写入冲突。
- 提交前检查 git diff --cached 和文件清单。界面截图请使用 Tests/Preview.swift 生成的演示数据。
- 公开分发修改版时保留许可与版权声明，标清修改内容。请为独立分发的版本选择独立的应用标识、数据目录和沙盒权限，避免覆盖用户现有的应用或密码库。
