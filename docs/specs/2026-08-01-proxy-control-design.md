# 代理中控 macOS App 设计规格

日期：2026-08-01  
状态：用户已批准，Alpha 已实现
工作名称：代理中控

## 1. 背景与目标

用户在同一台 Mac 上同时运行星云加速器、Clash Verge、v2rayN 等代理软件。Claude Code、Claude Desktop 和浏览器中的 Claude 扩展必须长期使用星云的“澳洲-住宅1”，否则出口 IP 跳变可能触发账号风险；但该住宅节点延迟较高，如果整机流量都经过它，普通网站会明显变慢。

星云目前没有公开 Clash/Mihomo 订阅入口，官网账号页只显示会员信息，本机保存文件也不是可直接导入的标准节点配置。因此第一版不提取、不解密、不复制星云凭据，采用“星云官方 TUN + Clash 普通线路”的双路径方案。

第一版必须同时实现：

1. Claude 三类客户端只通过一个受控的本机代理入口联网。
2. 受控入口的出站连接固定绑定星云 TUN；TUN 消失时立即断流，绝不回落到真实 IP。
3. 普通应用继续通过 Clash Verge 的高速节点，并让 Clash 出站绕过星云 TUN。
4. Claude 运行期间锁定“澳洲-住宅1”，禁止断开、重连、测速或自动切换该节点。
5. 保留以后接入官方订阅或单节点配置的 Provider Adapter，但第一版不依赖客服回复。

## 2. 范围

### 2.1 第一版包含

- macOS 菜单栏原生 App。
- Apple Silicon，最低 macOS 14；首要验收环境为 macOS 15.7.7 arm64。
- 星云“澳洲-住宅1”状态确认、TUN 识别和安全锁。
- Clash Verge 普通线路识别、当前节点展示和真实延迟读取。
- Claude 本机安全网关。
- Claude Code、Claude Desktop、Claude 专用 Chrome Profile 的受保护启动入口。
- 冲突检测、状态恢复、日志脱敏和系统通知。
- 可重复构建的 `.app` 和 `.dmg`，最终由 CI 生成固定名称的安装包。

### 2.2 第一版不包含

- 手机端、TikTok/Instagram 账号管理或发帖自动化。
- Windows 版本。
- 破解、解密或上传星云账户、节点凭据和会话令牌。
- 在 Claude 运行期间测试、切换、重连“澳洲-住宅1”。
- 未经验证的自动故障转移到其他国家或其他澳洲节点。
- 自动导入浏览器 Cookie；Claude 专用浏览器登录由用户本人完成。

## 3. 方案对比与选择

### 3.1 已选择：星云 TUN + Clash 双路径

星云继续通过官方客户端建立“澳洲-住宅1”TUN。Claude 不直接使用系统网络，而是连接本机安全网关；网关把出站连接绑定到星云的 `utun` 接口。普通应用使用 Clash 本地端口，Clash 出站绑定真实的 Wi-Fi/以太网接口，避免经过星云形成双重代理。

优点：不需要星云订阅，不复制凭据，可以同时得到两个出口。  
代价：必须验证 Mihomo 的物理接口绑定在当前 macOS 和网络环境中真实生效；验证失败时禁止进入保护模式。

### 3.2 备选：虚拟机隔离

将星云和 Claude 放进独立虚拟机。隔离最清楚，但资源占用、登录和文件协作成本过高，不作为第一版。

### 3.3 未来：官方订阅或单节点 Provider

如果客服以后提供 Clash/Mihomo 订阅或标准节点配置，只新增 Provider Adapter，将 Claude 安全网关的出站换成该 Provider；界面、进程锁和客户端启动方式保持不变。

## 4. 总体架构

```text
普通浏览器 / YouTube / 其他应用
              │ macOS 系统代理
              ▼
     Clash Verge 127.0.0.1:7897
              │ 强制绑定物理接口 en0/enX
              ▼
        高速普通节点出口

Claude Code / Claude Desktop / Claude 专用 Chrome
              │ HTTP CONNECT
              ▼
     Claude 安全网关 127.0.0.1:17891
              │ requiredInterface = 星云 utun
              ▼
      星云 TUN“澳洲-住宅1”
```

两个路径互不共享代理选择。Clash 可以切换普通节点，但不能改变 Claude 网关绑定的星云 TUN；星云节点在 Claude 活跃期间不可更改。

## 5. 核心组件

### 5.1 MenuBar App

使用 Swift 6、SwiftUI 和少量 AppKit。菜单栏图标表达全局状态：

- 灰色：未进入保护模式。
- 绿色：Claude 保护模式完整成立。
- 黄色：普通线路异常，但 Claude 仍安全。
- 红色：Claude 网关关闭或星云保护条件不成立。

App 不以开发脚本作为普通用户入口。最终交付为可双击安装的 `.dmg`。

### 5.2 TunnelGuardian

只在以下条件全部成立时授权 Claude 网关出站：

1. `astral-tun` 进程存在。
2. 默认或探测路由使用星云网关 `172.18.0.1` 和 `utunN`。
3. 当前星云 UI 只读识别为“澳洲-住宅1”。
4. 当前 `utunN` 与进入保护模式时锁定的接口一致。

保护模式建立后不主动测速澳洲节点。Guardian 只读取进程、路由和接口事件，不触发重连或切换。

### 5.3 ClaudeGateway

使用 Network.framework 实现仅监听 `127.0.0.1:17891` 的 HTTP/HTTPS 代理，支持 HTTPS `CONNECT` 和必要的普通 HTTP 转发。

安全要求：

- 每条出站连接必须设置 `NWParameters.requiredInterface` 为当前星云 `utun`。
- TUN 不存在、接口改变或 Guardian 失效时，拒绝新连接并关闭现有连接。
- 不允许系统路由自动回落到物理接口。
- 仅监听回环地址，不接受局域网连接，不保存浏览内容。
- 端口被占用时不选择随机端口继续运行，而是阻止保护模式并给出明确提示。

### 5.4 ClashAdapter

通过 Clash/Mihomo External Controller 读取：

- Core 状态和版本。
- 当前代理组与已选节点。
- 代理延迟和失败状态。
- 当前监听端口。

App 生成独立的 Clash Verge Merge 覆写，只管理本项目需要的字段，不覆盖订阅、规则组或用户节点。覆写将 Mihomo 出站绑定到当前物理网络接口。每次进入保护模式都要进行独立路径验证；若无法证明 Clash 绕过星云 TUN，则不宣布“双路径已就绪”。

Controller Secret 只在本机读取、内存使用和脱敏记录，不显示在界面或日志中。

### 5.5 SystemProxyCoordinator

同一时间只允许一个组件拥有 macOS 系统代理设置。进入保护模式时：

1. 记录当前网络服务及 HTTP/HTTPS/SOCKS 代理状态。
2. 确认系统代理指向 Clash Verge，而不是 v2rayN、极光或其他端口。
3. 仅在用户主动进入保护模式后修改代理。
4. 监控其他代理软件是否抢占设置；发现漂移时暂停普通线路并提示，不反复争抢。
5. 退出时只恢复本组件仍然拥有的设置，避免覆盖用户随后手动做出的修改。

### 5.6 ClaudeLaunchers

App 提供三个受保护入口：

- **Claude Code**：打开新终端会话，注入 `HTTP_PROXY`、`HTTPS_PROXY` 和 `ALL_PROXY`，全部指向 ClaudeGateway；允许用户选择工作目录。
- **Claude Desktop**：以独立实例启动，并明确指定本地 ClaudeGateway 作为代理。
- **Claude 浏览器**：使用独立 Chrome `user-data-dir`，所有该 Profile 流量走 ClaudeGateway。用户自行登录 Claude 并安装浏览器扩展。

Claude Desktop 和 Chrome 的启动参数必须先通过独立网络测试证明代理确实生效。若当前版本不接受显式代理参数，对应启动按钮保持不可用，不允许回退为普通启动。任何已经在保护模式外启动的 Claude 进程都标记为“未受保护”。App 不宣称可以在进程运行后无损改写其代理；用户需要关闭并从受保护入口重新打开。

### 5.7 ClaudeProcessMonitor

监控：

- Claude Desktop 主进程。
- `claude`、`claude-code` 及其终端子进程。
- 带本项目专用 `user-data-dir` 参数的 Chrome 进程。

只要其中任一进程活跃：

- 禁止断开、重连、测试或切换“澳洲-住宅1”。
- 禁止退出保护模式。
- 允许切换 Clash 的普通节点，因为该路径已经物理隔离。
- 若星云 TUN 丢失，ClaudeGateway 立即断流，不自动切换到其他节点。

### 5.8 ProviderAdapter

定义稳定接口：`prepare()`、`currentIdentity()`、`requiredInterface()`、`status()`、`stop()`。

第一版实现 `AstralTunProvider`。未来的 `ClashSubscriptionProvider` 或 `SingBoxNodeProvider` 只能接收用户主动提供的标准配置，不读取或破解星云加密文件。

## 6. 状态机与操作流程

### 6.1 状态

- `idle`：网关关闭，未承诺 Claude 安全。
- `preparing`：检查 Claude 进程、星云节点、TUN、Clash 和物理接口。
- `protected`：双路径验证通过，Claude 启动入口可用。
- `degraded`：普通 Clash 路径异常，但 ClaudeGateway 仍绑定星云 TUN。
- `blocked`：星云节点错误、TUN 缺失、端口冲突或已有未受保护 Claude 进程。

### 6.2 进入保护模式

1. 只读检查当前是否存在 Claude 进程；存在则阻止并要求关闭。
2. 打开星云主界面，只读确认当前节点为“澳洲-住宅1”。
3. 用户主动确认后才允许连接星云；不得自动选择其他节点。
4. 识别并锁定星云 `utun`。
5. 启动 ClaudeGateway，并验证其连接被绑定到该 `utun`。
6. 识别真实物理接口，应用 Clash Merge 覆写。
7. 验证普通 Clash 路径没有经过星云 TUN。
8. 设置系统代理到 Clash，并进入 `protected`。

### 6.3 运行期间

- 普通节点延迟从 Clash Controller 实时读取。
- 澳洲节点只显示“已连接/已锁定/接口名称”，不主动测速。
- 监控进程、路由、物理接口、系统代理和睡眠唤醒事件。
- 物理网络切换后先暂停普通路径、重新验证 Clash；ClaudeGateway 继续严格绑定原 TUN，不能回落。

### 6.4 退出保护模式

1. 检查所有 Claude 进程均已退出。
2. 停止 ClaudeGateway，清理活动连接。
3. 恢复仍由本组件持有的系统代理设置。
4. 是否断开星云由用户点击决定；App 不自动断开。

## 7. 菜单栏界面

主面板按安全优先级排列：

1. **Claude 保护**：保护状态、运行中的 Claude 客户端、澳洲 IP 锁状态。
2. **澳洲住宅线路**：节点名、TUN 接口、被锁定原因；不显示自动切换按钮。
3. **普通网络**：Clash 当前节点、真实延迟、物理接口、切换节点入口。
4. **启动 Claude**：Code、Desktop、Claude 浏览器三个按钮。
5. **冲突软件**：Clash Verge、v2rayN、极光、星云各自是否正在占用系统代理/TUN。
6. **诊断**：复制脱敏诊断、打开相关软件、查看操作日志。

危险操作使用明确文案，不使用含糊的总开关。Claude 活跃时，涉及星云的操作按钮禁用并显示原因。

## 8. 错误处理

- **星云未安装**：保护模式不可用，提供官方客户端路径提示。
- **辅助功能权限缺失**：无法确认节点时阻止进入保护模式，指导用户在系统设置授权。
- **当前节点不是澳洲-住宅1**：阻止启动 Claude，不自动代选节点。
- **星云 TUN 丢失**：立即关闭 ClaudeGateway 所有连接，红色通知；不自动重连。
- **Clash 不可用**：Claude 路径保持安全，状态转为 `degraded`，普通线路不自动改走澳洲。
- **物理接口改变**：暂停普通路径，重新生成并验证 Clash 覆写。
- **系统代理被其他软件抢占**：停止宣称普通线路可用，提示用户选择唯一控制者。
- **已有未受保护 Claude 进程**：阻止进入保护模式，要求先退出。
- **Claude Desktop/Chrome 不接受代理参数**：禁用对应启动入口并显示验证失败，不以系统代理作为隐式回退。
- **睡眠/唤醒**：唤醒后默认重新验证；验证完成前 ClaudeGateway 拒绝出站。

## 9. 隐私与安全

- 不读取或破解星云的加密 `info` 文件。
- 不记录代理目标 URL、Claude 对话内容、浏览历史或节点凭据。
- 日志只记录状态转换、接口名、进程状态和脱敏错误码。
- 所有管理接口和 ClaudeGateway 只绑定回环地址。
- Clash Controller Secret、账户邮箱和任何令牌不得进入日志、崩溃报告或 UI。
- 不修改 `/etc/sudoers`，不安装免密管理员规则。
- 不关闭系统安全机制，不绕过 macOS 权限提示或签名要求。

## 10. 测试策略

### 10.1 自动测试

- 状态机转换和禁止条件。
- Claude 进程识别。
- 路由/TUN/物理接口解析。
- HTTP CONNECT 转发和 `requiredInterface` 绑定。
- TUN 消失时拒绝新连接并关闭现有连接。
- Clash Merge 最小化写入和回滚。
- 系统代理所有权与恢复规则。
- 日志脱敏扫描。

### 10.2 集成测试

- 使用模拟接口和本地测试代理验证双路径，不改变真实星云节点。
- 模拟 TUN 消失、Clash 崩溃、端口占用、系统代理漂移和睡眠唤醒。
- 验证未受保护 Claude 进程会阻止进入保护模式。

### 10.3 真实环境验收

真实验收必须在用户明确同意、Claude 全部关闭时进行：

1. 确认星云当前节点为“澳洲-住宅1”。
2. 进入保护模式，分别记录普通浏览器和 Claude 专用浏览器的实际出口 IP，证明二者不同。
3. 普通浏览器切换一个 Clash 节点，确认 Claude 出口 IP 不变。
4. 启动 Claude 后尝试退出、断开或测试星云，确认全部被阻止。
5. 使用模拟故障验证 ClaudeGateway 断流，不在真实 Claude 会话期间主动断开星云。
6. 验证现有“澳洲节点开关.app”和原 L2TP VPN 均未被修改。

## 11. 验收标准

- 普通浏览器和 Claude 专用浏览器可以同时访问网络，并测得两个不同、符合预期的真实出口 IP。
- Claude 三类客户端只能通过 ClaudeGateway 启动并联网。
- Claude 活跃时，任何星云断开、重连、测速或节点切换操作都会被阻止。
- 星云 TUN 丢失时，ClaudeGateway 不会回落到本地真实网络。
- Clash 普通节点可以独立切换，Claude 澳洲出口保持不变。
- 澳洲节点不会参与最低延迟自动选择。
- 不提取、不展示、不上传星云或 Clash 凭据。
- 现有“澳洲节点开关”保持独立可用。
- 用户无需安装 Xcode、Node.js 或命令行依赖即可使用最终安装包。
- README 顶部只在安装包和 CI 实际验证后才出现可点击的一键下载入口。

## 12. 实施阶段

1. **只读探测器**：进程、路由、TUN、物理接口、Clash Controller 和冲突软件。
2. **ClaudeGateway**：本地代理、接口绑定、断流保护和自动测试。
3. **ClaudeLaunchers**：Code、Desktop、专用 Chrome Profile。
4. **Clash 双路径**：Merge 覆写、物理接口绑定、系统代理所有权和真实路径验证。
5. **菜单栏 UI**：状态机、通知、诊断和错误指引。
6. **真实验收与打包**：用户授权下验证双出口，生成 `.app`/`.dmg` 和可重复 CI。

任何阶段若无法证明“Claude 不会回落真实 IP”或“Clash 普通路径确实绕过星云”，均不得把该阶段标记为完成。
