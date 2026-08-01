# 代理中控

[下载 macOS Apple Silicon 安装包](https://github.com/FIONN191/proxy-control/releases/latest/download/ProxyControl-macOS-arm64.dmg)

macOS 桌面代理编排工具：提供标准主窗口、Dock 图标和菜单栏盾牌入口。Claude Code、Claude Desktop 和 Claude 专用 Chrome 固定走星云“澳洲-住宅1”，普通浏览器与 YouTube 同时继续使用 Clash Verge 的高速节点。

> 当前为 `0.1.2-alpha`。安装包已可运行，并已加入正式的盾牌双线路 App 图标；真实“澳洲-住宅1”双路径仍需用户在自己的星云登录状态下完成首次现场验收。

## 它解决什么

- Claude 使用本机 `127.0.0.1:17891` 安全网关，网关出站强制绑定星云实际 `utunN`；TUN 丢失或变化时关闭连接，不回落真实 IP。
- Clash Verge 通过 Mihomo Unix Controller 临时绑定当前物理接口（如 `en0`），普通网站不再被高延迟澳洲住宅线路拖慢。
- 系统 HTTP、HTTPS、SOCKS 代理由单一所有权逻辑指向 Clash；退出时只恢复本 App 仍然持有的设置，不覆盖其他软件后来的修改。
- 每两秒读取 Clash 已有延迟历史，显示当前节点和最低延迟节点；只有点击按钮才切换普通 Clash 节点。
- Claude 活跃时禁止退出保护模式。App 不提供星云切换、重连或测速按钮。

## 第一次使用

1. 退出已经普通启动的 Claude Code、Claude Desktop 和 Claude 浏览器窗口。
2. 打开星云加速器，手动选择并连接“澳洲-住宅1”，保持星云主窗口可见。代理中控不会替你选择或切换星云节点。
3. 打开 Clash Verge，保持系统代理模式；Clash TUN 不需要开启。
4. 下载 DMG，把“代理中控”拖到 `Applications`，弹出 DMG，然后从“应用程序”打开。启动后会显示普通主窗口、Dock 图标和菜单栏盾牌。
5. 点击“进入保护模式”。只有星云节点、TUN、Claude 网关、Clash 物理接口和系统代理检查成立时才显示完整保护。
6. 从 App 内按钮启动 Claude Code、Claude Desktop 或“Claude 浏览器”。浏览器入口使用独立 Chrome Profile，需要你在该 Profile 中自行登录并安装 Claude 扩展。

使用期间可以手动切换 Clash 普通节点，也可以点击“切到最低延迟”；不要在星云客户端中切换、重连或测速澳洲住宅节点。

关闭主窗口不会退出 App，也不会停止后台监控；可以点击 Dock 图标，或从菜单栏盾牌中选择“打开主窗口”重新显示。需要结束进程时，请使用界面或 App 菜单中的“退出代理中控”。

## 状态说明

- 绿色：Claude 安全网关与 Clash 普通路径均已确认。
- 黄色：Claude 网关仍锁定澳洲 TUN，但普通 Clash 路径异常或未验证。
- 红色：TUN、节点或网关保护条件失效；Claude 网关会停止，避免直接联网。
- 灰色：尚未进入保护模式。

## 安全与隐私

- 不读取、破解或上传星云加密配置、账号凭据、Cookie 或会话令牌。
- 不记录 Claude 对话、代理目标 URL 或浏览历史。
- Clash Controller 只通过本机 Unix Socket 使用，Secret 不显示、不写日志。
- 澳洲节点延迟不由本 App 测试；界面中的延迟只来自 Clash 已有历史。
- 不修改旧项目“澳洲节点开关”、L2TP VPN 或星云客户端文件。

## Alpha 限制

- 星云节点识别依赖主窗口可见，并可能需要在“系统设置 → 隐私与安全性”中批准自动化/辅助功能访问。
- 安装包目前为 ad-hoc 签名，尚无 Apple Developer ID 公证；Gatekeeper 可能提示无法验证开发者。请使用 Finder 的“打开”流程确认，不要关闭系统安全机制。
- ClaudeGateway Alpha 只实现 HTTPS 所需的 HTTP `CONNECT`；普通 HTTP 请求会被拒绝。
- Claude Desktop 和浏览器启动参数必须在真实澳洲 TUN 下完成首次验收，未验证前请关注界面状态。

## 开发与验证

产品规格与验收边界：

- [`docs/specs/2026-08-01-proxy-control-design.md`](docs/specs/2026-08-01-proxy-control-design.md)
- [`docs/validation/2026-08-01-alpha-validation.md`](docs/validation/2026-08-01-alpha-validation.md)

从源码验证（开发者入口）：

```bash
swift test
./scripts/build-dmg.zsh
```

Mihomo 的运行配置和出站接口语义参考官方文档：

- [Mihomo API `/configs`](https://wiki.metacubex.one/en/api/)
- [Mihomo `interface-name`](https://wiki.metacubex.one/en/config/general/#outbound-interface)
