# Ruijie-Auto-Login

广东科学技术职业学院 锐捷Web认证脚本

> ⚠️ **重要提示**: 原作者（error7904）已离校长时间未更新，本仓库为新维护版本，继续为广科院同学提供支持。

## 简介

本脚本用于广东科学技术职业学院（珠海校区/广州校区）的锐捷 ePortal 网页认证自动化。

## ⚠️ 网络运营商信息

| 宿舍楼 | 运营商 |
|--------|--------|
| 9栋 - 22栋 | 联通 |
| 其他楼栋 | 电信 |

> 📌 **注意**: 如果使用联通网络的同学无法使用脚本，请提交 Issue 反馈，我们会尽快跟进。

## 关于多设备检测与绕过

校园网通常会检测多设备同时上网，但屏蔽方法非常简单：

### 原理说明

校园网通过 **MAC 地址** 来识别设备数量。通过 **NAT (网络地址转换)** 技术，可以让校园网只检测到一个 MAC 地址，所有流量都通过这个地址转发。

### 简易版解决方案（推荐）

使用 OpenWrt 或其衍生版本（如 ImmortalWrt、PandoraBox 等）的路由器，路由器本身已经自带 NAT 配置，默认就会让校园网只识别到一个 MAC 地址。

**操作步骤：**
1. 电脑/手机连接路由器 WiFi 或网线
2. 路由器WAN口连接校园网网口
3. 路由器LAN口/WiFi 连接你的设备
4. 路由器会自动进行 NAT 转换

### 手动检测方法

如果你不确定路由器是否正常工作，可以：

```bash
# 在路由器上执行，查看 WAN 口 MAC
ifconfig eth0 | grep HWaddr

# 或者查看校园网认证页面显示的 MAC 地址
```

如果两者一致，说明 NAT 正常工作 ✅

### 注意事项

- 🚫 不要同时使用路由器 WAN 口和电脑直连校园网
- ✅ 建议所有设备都通过路由器上网

## 功能特点

- ✅ **实时日志输出** - 每一步都有详细的状态提示
- ✅ **多环境适配** - 自动检测多种网络环境
- ✅ **美化输出** - 彩色日志，更清晰直观
- ✅ **自动重试** - 智能检测网络状态
- ✅ **错误提示** - 详细的中文错误信息
- ✅ **一键配置** - setup.sh 自动安装配置

## 环境要求

- Linux / macOS / Windows (WSL)
- OpenWrt 路由器
- curl 工具

## 安装

### 方法1: 一键配置（推荐）

最简单的安装方式，一键配置并设置自动登录：

```bash
# 下载配置脚本
wget https://raw.githubusercontent.com/example-user/Ruijie-Auto-Login/main/setup.sh

# 运行配置（需要root权限）
chmod +x setup.sh
sudo sh setup.sh
```

配置过程：
1. 自动检测并安装必要工具
2. 自动下载认证脚本
3. **互动式界面**，输入用户名和密码
4. 自动测试认证
5. **自动配置定时任务**（凌晨5点-7点，每5分钟尝试）

### 方法2: 直接下载

```bash
wget https://raw.githubusercontent.com/example-user/Ruijie-Auto-Login/main/ruijie_student.sh
chmod +x ruijie_student.sh
```

### 方法3: 克隆仓库

```bash
git clone https://github.com/example-user/Ruijie-Auto-Login.git
cd Ruijie-Auto-Login
```

## 使用方法

### 基础用法

```bash
./ruijie_student.sh <用户名> <密码>

# 示例
./ruijie_student.sh 2023000001 123456
```

### 学生账号

```bash
./ruijie_student.sh 你的学号 你的密码
```

### 教师账号

```bash
./ruijie_teacher.sh 你的工号 你的密码
```

## 输出示例

```
==========================================
  锐捷网络认证助手 v2.0
  广东科学技术职业学院专用
==========================================

[STEP] 检测网络连接状态...
[INFO] 尝试连接: http://www.google.cn/generate_204
[✓] 检测成功: http://www.google.cn/generate_204 (HTTP 204)
[✓] 网络已连接，无需认证！
```

或认证时：

```
[STEP] 检测网络连接状态...
[⚠] 未检测到网络连接，开始认证流程...
[STEP] 获取认证页面...
[✓] 获取成功: http://10.x.x.x/...
[STEP] 构建认证参数...
[✓] 参数构建完成
[STEP] 正在提交认证信息...
[STEP] 验证认证结果...
==========================================
  认证成功！🎉
  现在可以正常上网了
==========================================
```

## OpenWrt 路由器定时任务

配合 OpenWrt 路由器实现自动认证：

### 1. 安装 curl

```bash
opkg update
opkg install curl
```

### 2. 设置定时任务

```bash
# 编辑定时任务
crontab -e

# 添加以下行（每5分钟检查一次）
*/5 * * * * /path/to/ruijie_student.sh 你的学号 你的密码 >> /var/log/ruijie.log 2>&1
```

### 3. 查看日志

```bash
tail -f /var/log/ruijie.log
```

## 网络维护说明

- 🏢 校园网维护范围：仅到墙壁网口
- 📞 如遇网口故障，请联系学校网络中心
- 🔧 路由器及之后的问题需要自行解决

## 常见问题

### Q: 提示"需要输入验证码"怎么办？
A: 当前脚本不支持验证码识别，建议在网页端手动认证一次后，再使用脚本。

### Q: 认证失败怎么办？
A: 
1. 检查用户名和密码是否正确
2. 检查网络是否正常
3. 尝试更换检测地址

### Q: 路由器上运行有问题？
A: 确保路由器已安装 curl：`opkg install curl`

### Q: 联通网络无法使用？
A: 请提交 Issue，告诉我们具体情况，我们会尽快跟进。

## 致谢

- 原始作者: [error7904](https://github.com/error7904)
- 参考项目: [RuijiePortalLoginShellScript](https://github.com/1203746884/RuijiePortalLoginShellScript)

## 许可证

GPL-3.0

## 更新日志

### v2.0 (2025-03)
- 新增一键配置脚本 (setup.sh)
- 互动式中文安装界面
- 自动配置定时任务（凌晨5点-7点，每5分钟）
- 新增实时日志输出
- 优化多环境适配
- 添加彩色终端输出
- 改进错误处理
- 添加校园网运营商信息
- 添加多设备检测说明

### v1.x
- 原始版本
- 基本认证功能

---

🌐 GitHub: https://github.com/example-user/Ruijie-Auto-Login
📧 问题反馈: 请提交 Issue
