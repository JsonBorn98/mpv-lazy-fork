# JsonBorn98 mpv-lazy fork

这是我基于 [hooke007/mpv_PlayKit](https://github.com/hooke007/mpv_PlayKit) 维护的个人 mpv-lazy fork，用来同步自己的 Windows mpv 便携配置、VapourSynth 滤镜预设、模型资源和部署脚本。

这个仓库不是面向大众重新打包的通用懒人包，而是一个可持续跟进上游的个人发行版：上游负责运行时基础，本仓库负责个人配置、依赖补齐和日常维护自动化。

## 项目模型

- 上游项目：`hooke007/mpv_PlayKit`
- 当前仓库：`JsonBorn98/mpv-lazy-fork`
- 主分支：`main`，作为个人稳定版使用
- 上游同步：周期性 merge 上游稳定节点，再选择性保留个人配置行为
- 上游原始说明：见 [README.upstream.MD](README.upstream.MD)

## 分层结构

- 上游运行时层：来自 `mpv_PlayKit` release、Scoop 安装目录或手动提供的基础包。
- 依赖同步层：`deploy/modules/dependency-sync/`，负责补齐模型、可选滤镜包和其他可下载依赖。
- 个人配置层：`portable_config/`，包含 mpv 配置、键位、脚本参数、shader 和 VS 预设。
- 运行时缓存层：`portable_config/_cache`、`saved-props.json`、`.engine`、`.engine.cache` 等本地产物，不纳入同步。

## 快速开始

如果本机已经通过 Scoop 安装 mpv：

```powershell
.\bootstrap.ps1 -ScoopApp mpv
```

如果目标目录已经存在，日常更新个人配置：

```powershell
.\deploy.ps1 -Action Update -TargetDir C:\Path\To\Mpv
```

如果只想补齐缺失模型或可选依赖：

```powershell
.\deploy.ps1 -Action Repair -TargetDir C:\Path\To\Mpv
```

如果需要清理运行时缓存：

```powershell
.\deploy.ps1 -Action ClearCache -TargetDir C:\Path\To\Mpv
```

完整部署、附加包、缓存和回滚说明见 [DEPLOY.md](DEPLOY.md)。

## 维护入口

- 配置、键位、菜单和 VS 预设优先改 `portable_config/`。
- 依赖、模型和附加包来源优先改 `deploy/manifest.json`。
- `deploy/modules/dependency-sync/` 只放依赖解析、下载、解压、校验和落盘逻辑。
- `DeploySupport.ps1` 保留通用路径、manifest、备份、压缩包和同步工具函数。
- `portable_config/scripts/uosc/`、`thumbfast.lua`、`contextmenu_plus.lua` 属于 vendored 或 third-party 派生代码，优先通过配置文件调整行为。
- 使用仓库根目录的 `mpv.com` 做配置验证，避免误用系统 PATH 中的 mpv。
