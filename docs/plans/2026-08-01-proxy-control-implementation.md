# 代理中控实施计划

日期：2026-08-01

状态：Alpha 实施完成；真实“澳洲-住宅1”双路径等待用户现场验收。

## 交付策略

先完成一个不会改动真实节点的可运行 Alpha，再逐步开放写操作。每个阶段必须通过自动测试和本机只读验证。涉及星云连接、断开、测速或节点切换的真实测试，只能在 Claude 全部关闭且用户明确同意后执行。

## 阶段 1：Swift 项目与领域模型

创建：

- `Package.swift`
- `Sources/ProxyControlCore/Models.swift`
- `Sources/ProxyControlCore/ProtectionStateMachine.swift`
- `Tests/ProxyControlCoreTests/ProtectionStateMachineTests.swift`

实现 `idle/preparing/protected/degraded/blocked` 状态、失败原因和转换规则。先写测试，再实现最小代码。

验证：

```bash
swift test
```

## 阶段 2：只读环境探测

创建：

- `Sources/ProxyControlCore/CommandRunner.swift`
- `Sources/ProxyControlCore/ProcessInspector.swift`
- `Sources/ProxyControlCore/NetworkInspector.swift`
- `Sources/ProxyControlCore/TunnelGuardian.swift`
- `Sources/ProxyControlCore/ClashInspector.swift`
- 对应测试文件和解析夹具

实现：

- Claude Desktop、Claude Code、专用 Chrome 的进程识别。
- `astral-tun`、`172.18.0.1`、`utunN` 识别。
- 物理接口和 macOS 系统代理读取。
- Clash 本地端口和 Controller 的只读检测。
- 所有输出脱敏。

验证：单元测试解析固定文本；本机命令只读执行，记录状态但不改变网络。

## 阶段 3：ClaudeGateway

创建：

- `Sources/ProxyControlCore/InterfaceResolver.swift`
- `Sources/ProxyControlCore/ClaudeGateway.swift`
- `Tests/ProxyControlCoreTests/ProxyRequestParserTests.swift`
- `Tests/ProxyControlCoreTests/GatewayPolicyTests.swift`

实现：

- 回环地址 `127.0.0.1:17891` 的 HTTP CONNECT 代理。
- 解析目标主机和端口。
- 每条出站连接设置 `NWParameters.requiredInterface` 为锁定的星云 `utun`。
- Guardian 失效时拒绝新连接并关闭现有连接。
- 端口占用时阻止保护模式。

验证：使用本地 mock 服务器验证 CONNECT；使用模拟 Guardian 验证断流。真实星云 TUN 只做接口存在性检查，不主动测试节点。

## 阶段 4：保护协调器与启动入口

创建：

- `Sources/ProxyControlCore/ProtectionCoordinator.swift`
- `Sources/ProxyControlCore/ClaudeLauncher.swift`
- `Tests/ProxyControlCoreTests/ProtectionCoordinatorTests.swift`

实现：

- 进入保护模式前的全部先决条件。
- Claude 活跃期间锁定退出和星云写操作。
- Claude Code 环境变量启动。
- Claude Desktop 显式代理启动。
- 独立 Chrome `user-data-dir` 显式代理启动。
- 现有未受保护 Claude 进程阻止进入保护模式。

验证：启动参数与环境变量单元测试；使用无网络 mock 可执行文件验证参数传递。

## 阶段 5：菜单栏 App

创建：

- `Sources/ProxyControlApp/ProxyControlApp.swift`
- `Sources/ProxyControlApp/AppModel.swift`
- `Sources/ProxyControlApp/MenuContentView.swift`

实现：

- `MenuBarExtra` 状态图标。
- Claude 保护、澳洲线路、普通网络、冲突软件和启动入口卡片。
- 每两秒刷新只读状态。
- 进入/退出保护模式按钮和明确的失败原因。
- 系统通知。

验证：编译、进程启动、菜单栏展示和只读状态刷新。

## 阶段 6：Clash 双路径

创建：

- `Sources/ProxyControlCore/ClashControllerClient.swift`
- `Sources/ProxyControlCore/ClashMergeManager.swift`
- `Sources/ProxyControlCore/SystemProxyCoordinator.swift`
- 对应测试

实现：

- 读取真实 Controller 地址、Secret、当前节点和实际延迟。
- 生成独立 Merge 覆写，将 Clash 出站绑定物理接口。
- 保存、应用和回滚系统代理设置。
- 检测 v2rayN/极光/其他软件抢占。
- 未证明物理隔离时不允许显示“双路径已就绪”。

验证：先对临时配置测试；再在真实 Clash 上只读核对；写入测试需要用户明确授权。

## 阶段 7：打包与交付

创建：

- `scripts/build-app.zsh`
- `scripts/build-dmg.zsh`
- `.github/workflows/build-macos.yml`
- `docs/validation/2026-08-01-alpha-validation.md`

实现：

- Release 构建。
- 标准 `.app` Bundle、Info.plist 和应用图标。
- 临时签名的本机 Alpha。
- 固定文件名 `ProxyControl-macOS-arm64.dmg`。
- README 在安装包真实存在并验证前保持“暂无可运行版本”。

验证：

```bash
swift test
swift build -c release
codesign --verify --deep --strict <app>
spctl --assess --type execute <app>
hdiutil verify <dmg>
```

未公证的本机 Alpha 允许 `spctl` 因 Developer ID 缺失而拒绝，但必须明确记录；不得绕过系统确认。

## 完成门槛

- 自动测试通过。
- App 和 DMG 可重复构建。
- ClaudeGateway 不存在真实 IP 回落路径。
- 未修改星云加密数据、旧“澳洲节点开关”或原 L2TP VPN。
- 任何尚未真实验证的能力在 UI 和 README 中明确标记为 Alpha/不可用。
