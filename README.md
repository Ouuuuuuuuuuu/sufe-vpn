# sufe-vpn — 上财 VPN 终端极简客户端 (macOS Apple Silicon)

无需安装 MotionPro 客户端、无需后台常驻进程，在终端一行命令即可连接上海财经大学校园网 VPN。

## 特性

- **零依赖开箱即用**：预编译 Release 内置修补版 `openconnect` 及全部动态库，TLS 证书校验直接使用 macOS 系统自带 `/etc/ssl/cert.pem`，同学无需安装 Homebrew 或编译环境。
- **凭据安全存储**：学号与密码保存在 **macOS 钥匙串（Keychain）** 中，不以明文落盘。
- **零后台常驻**：连接后仅运行单个 `openconnect` 进程，`vpn off` 后完全退出释放内存。
- **修复官方 OpenConnect 断连/截断问题**：内含针对上财 Array VPN 大体积 JSON 路由表的缓冲区补丁（[patches/openconnect-9.21-array-large-json.patch](patches/openconnect-9.21-array-large-json.patch)）。

## 适用环境

- macOS（Apple 芯片：M1 / M2 / M3 / M4，`arm64`）

## 一键安装

打开 macOS「终端」，执行：

```bash
curl -fsSL https://raw.githubusercontent.com/Ouuuuuuuuuuu/sufe-vpn/main/install.sh | bash
```

安装完成后使环境变量生效：

```bash
source ~/.zprofile
```

## 日常使用

```bash
# 1. 首次使用：保存上财学号/工号与密码（存入 macOS 钥匙串）
vpn save

# 2. 连接校园网 VPN（首次会提示输入 Mac 开机密码以授权创建虚拟网卡）
vpn on

# 3. 查看连接状态与校园网连通性
vpn status

# 4. 断开 VPN
vpn off
```

其他常用命令：

```bash
vpn on vpn2                 # 切换备用节点 vpn2.sufe.edu.cn:443
vpn on --host <host:port>   # 指定自定义节点
vpn log                     # 查看最近连接日志 (/tmp/sufe-vpn.log)
vpn clear                   # 清除钥匙串中保存的账号密码
vpn version                 # 查看版本与 OpenConnect 协议支持
```

## 常见问题

- **提示 `command not found: vpn`**：请执行 `source ~/.zprofile` 或重开一个终端窗口。
- **连接失败**：运行 `vpn log` 查看详细日志；若主节点异常，可尝试备用节点 `vpn on vpn2`。
- **忘记或更换密码**：重新运行 `vpn save` 覆盖钥匙串中的凭据即可。

## 卸载

```bash
curl -fsSL https://raw.githubusercontent.com/Ouuuuuuuuuuu/sufe-vpn/main/uninstall.sh | bash
# 如需连同钥匙串里的账号密码一起清除：
curl -fsSL https://raw.githubusercontent.com/Ouuuuuuuuuuu/sufe-vpn/main/uninstall.sh | bash -s -- --purge-keychain
```

## 为什么不能直接 `brew install openconnect`？

上财 VPN 使用 Array Networks 协议（`--protocol=array`），服务端下发的路由表 JSON 超过 OpenConnect 9.21 原版 `array.c` 中 `do_json_request()` 固定的 16 KB 栈缓冲区与单次 `ssl_read()` 上限，会导致配置解析失败。

本项目通过 [patches/openconnect-9.21-array-large-json.patch](patches/openconnect-9.21-array-large-json.patch) 将 `do_json_request()` 改为 512 KB 动态缓冲区并循环读取完整 JSON，从而稳定完成握手与分流路由配置。

## 从源码自行编译

如果你不想使用预编译二进制包，可以在安装 Xcode 命令行工具与 Homebrew 依赖后自行编译：

```bash
brew install gnutls pkg-config
git clone https://github.com/Ouuuuuuuuuuu/sufe-vpn.git
cd sufe-vpn
./install.sh --from-source
```

## 开源许可与第三方声明

- 本仓库脚本（`bin/vpn`、`install.sh`、`uninstall.sh`、`scripts/*`）基于 **MIT License** 开源，详见 [LICENSE](LICENSE)。
- 打包分发的 `openconnect`、`vpnc-script` 及相关加密依赖库遵循各自上游开源协议（LGPL-2.1-only / GPL-2.0-or-later 等），详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
