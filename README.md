# Antigravity 中文汉化指南与一键脚本（Windows 无改包方案）

记录 Google **Antigravity 桌面端（2.38.0+）** 在 Windows 下的无改包中文汉化实操全过程，并提供一键下载、SHA-256 校验、生成「零常驻中文快捷方式」及卸载清理的 PowerShell 脚本。

> **致谢与声明**：核心汉化工具由开源项目 [yuexps/Antigravity-Hans](https://github.com/yuexps/Antigravity-Hans) 提供。本仓库不包含任何第三方二进制分发文件，仅整理实操文档、避坑记录与自动化安装脚本（运行时直接从上游 GitHub Releases 拉取并校验 `SHA256SUMS`）。

---

## 为什么选择无改包方案

Antigravity 桌面端基于 Electron（Chromium 内核）构建，其 AI Agent 侧边栏、设置面板等核心界面属于独立前端应用，常规 VS Code 语言包无法覆盖。

社区目前主要有两条技术路线：

| 方案 | 代表项目 | 原理 | 优点 | 代价 |
| :--- | :--- | :--- | :--- | :--- |
| **无改包动态注入（本仓库采用）** | [yuexps/Antigravity-Hans](https://github.com/yuexps/Antigravity-Hans) | 启动时通过本机 CDP（Chrome DevTools Protocol）在内存中实时替换 UI 文案 | 不改动 `app.asar`、不破坏官方签名、官方自动更新无冲突、标题栏可随时切回英文 / 保留英文选项名 | 需要通过中文快捷方式或守护进程启动；原生托盘菜单仍为英文 |
| **修改 `app.asar` 静态补丁** | [antigravity-cn-community/Antigravity-Chinese-Localization](https://github.com/antigravity-cn-community/Antigravity-Chinese-Localization) / [qqxpee/antigravity2-cn](https://github.com/qqxpee/antigravity2-cn) | 解包/替换 `resources/app.asar` | 直接点击原版图标即中文，覆盖原生右键菜单与托盘 | 修改官方包；每次官方自动更新后会恢复英文，需要重新打补丁 |
| **无改包增强套件** | [nkjDSLcvanv/antigravity-codex-theme](https://github.com/nkjDSLcvanv/antigravity-codex-theme) | 本机 CDP 注入（含主题、额度、字体、汉化） | 功能丰富，支持 `--only` 按需启用 | 依赖 Node.js 环境 |

### 快捷方式模式的工作原理

1. 点击生成的**中文快捷方式**时，先启动 `antigravity-hans.exe`，由它拉起你电脑里原本的官方 `Antigravity.exe`，仅在启动参数中附加一个限本机访问的调试端口（CDP）。
2. 窗口加载后，汉化程序通过该本地调试通道注入翻译脚本，在**内存**中实时将界面英文替换为中文，同时自动跳过代码编辑区、用户输入与 AI 对话正文。
3. **零开机自启、零常驻托盘**：硬盘上的官方文件零改动；当你彻底退出（`Quit`）Antigravity 时，本次附带的翻译监视进程也随之自动退出。

---

## 快速开始（Windows）

### 方式一：运行本仓库一键脚本（推荐）

在 Windows PowerShell 中执行（默认模式：**卸载旧守护 + 下载校验最新 Release + 生成桌面中文快捷方式**）：

```powershell
# 1. 克隆本仓库
git clone https://github.com/xiangbiaoqiao/antigravity-zh-setup.git
cd antigravity-zh-setup

# 2. 一键安装（零常驻中文快捷方式模式）
powershell -ExecutionPolicy Bypass -File .\scripts\install-antigravity-hans.ps1
```

脚本支持以下模式参数：

```powershell
# 默认：零常驻中文快捷方式模式（不开机自启、不占托盘）
.\scripts\install-antigravity-hans.ps1 -Mode Shortcut

# 可选：安装登录自启后台守护模式（打开官方原版图标时自动接管）
.\scripts\install-antigravity-hans.ps1 -Mode Service

# 可选：更新已有二进制到官方最新 Release
.\scripts\install-antigravity-hans.ps1 -Mode Update

# 彻底卸载：停掉守护、移除自启并删除本地安装目录
.\scripts\install-antigravity-hans.ps1 -Mode Uninstall
```

### 方式二：手动命令实操步骤

如果你希望一步步手动完成，以下是我们在 Windows（Antigravity `2.38.0` + `Antigravity-Hans v0.5.6`）实测通过的完整流程：

#### 1. 下载二进制与官方校验文件

```powershell
$installDir = Join-Path $env:LOCALAPPDATA "Programs\antigravity-hans"
New-Item -ItemType Directory -Path $installDir -Force | Out-Null

$release = Invoke-RestMethod -Uri "https://api.github.com/repos/yuexps/Antigravity-Hans/releases/latest" -Headers @{ "User-Agent" = "PowerShell" }
$tag = $release.tag_name

Invoke-WebRequest -Uri "https://github.com/yuexps/Antigravity-Hans/releases/download/$tag/antigravity-hans-windows-amd64.exe" `
  -OutFile (Join-Path $installDir "antigravity-hans.exe") -UseBasicParsing
Invoke-WebRequest -Uri "https://github.com/yuexps/Antigravity-Hans/releases/download/$tag/SHA256SUMS" `
  -OutFile (Join-Path $installDir "SHA256SUMS") -UseBasicParsing
```

#### 2. 校验 SHA-256 哈希

```powershell
$actual = (Get-FileHash (Join-Path $installDir "antigravity-hans.exe") -Algorithm SHA256).Hash.ToLower()
$expected = Get-Content (Join-Path $installDir "SHA256SUMS") | Where-Object { $_ -match "antigravity-hans-windows-amd64\.exe" }
Write-Output "Actual:   $actual"
Write-Output "Expected: $expected"
```

#### 3. 生成零常驻桌面中文快捷方式

```powershell
$exe = Join-Path $installDir "antigravity-hans.exe"
# 如果此前装过后台守护，先卸载自启
& $exe --service uninstall
# 生成桌面中文快捷方式
& $exe --shortcut --app
```

确认无后台自启残留：

```powershell
& $exe --service status
# 期望输出：后台守护服务未安装
```

#### 4. 彻底退出原版 Antigravity 并通过中文快捷方式启动

1. 右键 Windows 任务栏右下角系统托盘里的 **Antigravity 图标**，点击 **`Quit`** 彻底退出进程。
2. 双击桌面新生成的 **Antigravity 中文快捷方式**（可右键固定到任务栏）。
3. 进入界面后，点击顶部标题栏的**翻译图标**可随时切换中/英文，或开启「**选项名保留英文**」。

---

## 实操避坑记录

1. **点窗口右上角 `X` 重启后为什么没汉化？**
   - Antigravity 点击右上角 `X` 默认只是**最小化到系统托盘**，主进程并未真正退出，再次打开会直接复用未开启调试端口的旧实例。
   - **解决**：必须右键任务栏右下角托盘里的 Antigravity 图标，点 **`Quit`** 彻底退出，再从中文快捷方式启动。
2. **不要在受限/沙箱子终端里安装 `--service`**
   - 部分 IDE/Agent 内置沙箱终端会在命令退出时回收子进程或隔离注册表自启写入，导致看似安装成功实则未持久化。
   - **解决**：涉及注册表自启或快捷方式的操作，直接在系统原生 PowerShell（`Win + R` → `powershell`）执行。
3. **Antigravity 官方自动更新后怎么办？**
   - 因为未修改官方 `app.asar`，官方更新不会报错，更新后继续用同一个中文快捷方式启动即可。
   - 若新版增加了尚未翻译的新按钮/设置文案，运行 `.\scripts\install-antigravity-hans.ps1 -Mode Update` 更新词库即可。
4. **如何完全还原？**
   - 直接点原本的官方 Antigravity 图标就是纯原版英文；或执行 `.\scripts\install-antigravity-hans.ps1 -Mode Uninstall` 彻底移除工具。

---

## 目录结构

```text
antigravity-zh-setup/
├── README.md                            # 原理说明、方案对比、实操与避坑文档
├── scripts/
│   └── install-antigravity-hans.ps1     # 一键下载、SHA-256 校验与模式管理脚本
├── LICENSE                              # MIT License
└── .gitignore
```

## License

[MIT](LICENSE)
