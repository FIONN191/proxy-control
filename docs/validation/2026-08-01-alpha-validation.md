# 代理中控 Alpha 验收记录

日期：2026-08-02
版本：0.1.2-alpha

## 自动测试

- 状态机、TUN 失效断流和 Claude 活跃退出锁。
- HTTP CONNECT 请求解析。
- Claude Code、Desktop、独立 Chrome Profile 启动参数。
- Clash Unix Controller 只读解析、已有延迟历史和最低延迟选择。
- Clash `interface-name` 临时绑定及所有权恢复逻辑。
- macOS 系统代理三类设置的所有权、漂移和恢复逻辑。
- 脱敏诊断不包含 Secret、Token 或 Password 字段。
- 默认测试共发现 33 项，其中 31 项自动执行通过，2 项现场测试默认跳过。
- 本机启用的 ClaudeGateway 回环监听现场测试另行执行并通过。
- 标准主窗口 Scene、Dock 前台应用配置和菜单栏双入口编译通过。
- 透明背景图标源文件可重复生成完整 macOS `.icns` 尺寸集，构建产物包含 `CFBundleIconFile=AppIcon.icns`。

## 本机只读现场检查

- macOS 15.7.7 arm64。
- Clash Verge Unix Controller 可读取，未读取或输出 Controller Secret。
- Clash 本地代理端口可通过回环 TCP 检查。
- 当前节点、已有延迟历史、物理接口和系统代理均能读取。
- 星云客户端运行但 TUN 未连接时，保护模式保持不可进入。
- `0.1.1-alpha` 主窗口已真实启动并完成视觉验收，窗口初始尺寸为 `520 × 760` 点。
- 关闭主窗口后进程保持运行；再次打开同一 App 会恢复原窗口，不生成新的进程实例。
- 构建产物不包含 `LSUIElement=true`，Dock 前台应用模式已生效，菜单栏盾牌入口继续保留。
- 未进入保护模式时端口 17891 不监听。
- 现场检查未切换、重连或测速星云“澳洲-住宅1”。

## 尚待用户现场验收

- 用户手动连接星云“澳洲-住宅1”并保持主窗口可见后，进入保护模式。
- 确认 ClaudeGateway 成功绑定实际 `utunN`。
- 确认 Clash 运行配置临时绑定当前物理接口，并在退出时恢复。
- 分别从受保护入口验证 Claude Code、Claude Desktop 和 Claude 专用 Chrome。
- Claude 运行期间确认退出保护按钮锁定；不要测试或切换澳洲节点。

## 发布说明

- 本地 Alpha 使用 ad-hoc 签名，没有 Apple Developer ID 公证。
- `spctl` 可能因缺少 Developer ID/公证而拒绝，这是预期限制；不通过脚本绕过系统确认。
- GitHub Actions 会重复运行测试、构建固定文件名 DMG 并校验产物。
- 外置盘挂载检查只用于本机持久构建；GitHub Actions 使用临时 Runner 工作区。
