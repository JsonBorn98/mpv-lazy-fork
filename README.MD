# JsonBorn98 的 mpv-lazy 个人 fork

这是基于 [hooke007/mpv_PlayKit](https://github.com/hooke007/mpv_PlayKit) 的个人 fork，用来维护我自己的 Windows mpv 便携配置、VapourSynth 滤镜预设、模型资源和部署脚本。

这个仓库的目标不是重新整理一份通用懒人包，而是把“上游懒人包运行时 + 我的配置偏好 + 我的滤镜/模型依赖”稳定迁移到任意一台 Windows 电脑。

旧仓库 [JsonBorn98/mpv-lazy](https://github.com/JsonBorn98/mpv-lazy) 保留为 legacy 参考；新的主仓库默认使用：

- `https://github.com/JsonBorn98/mpv-lazy-fork.git`

## 分层模型

- 上游运行时层：来自 `hooke007/mpv_PlayKit` 或 Scoop 安装目录。
- 依赖同步层：`deploy/modules/dependency-sync/`，负责补齐缺失的模型、滤镜附加包和可下载依赖。
- 个人配置层：`portable_config/`，负责 mpv 配置、键位、脚本参数、shader 和 VS 预设。
- 运行时缓存层：`portable_config/_cache`、`.engine`、`.engine.cache` 等本地产物，不进入同步。

## 推荐用法

如果本机已经用 Scoop 装好了 mpv：

```powershell
.\bootstrap.ps1 -ScoopApp mpv
```

这条命令会从个人 fork 拉取配置，先解析依赖，再把个人配置层叠加到目标运行目录。

对已经存在的运行目录，日常更新用：

```powershell
.\deploy.ps1 -Action Update -TargetDir C:\Path\To\Mpv
```

如果只想补齐缺失模型或可选依赖，不做整包更新：

```powershell
.\deploy.ps1 -Action Repair -TargetDir C:\Path\To\Mpv
```

更完整的部署、附加包、缓存清理和回滚说明见 [DEPLOY.md](DEPLOY.md)。

## 与上游的关系

- `upstream`：`hooke007/mpv_PlayKit`
- `origin`：`JsonBorn98/mpv-lazy-fork`
- `legacy`：`JsonBorn98/mpv-lazy`

后续同步上游时优先 merge 上游稳定节点，再选择性保留个人配置行为。上游原始说明保留在 [README.upstream.MD](README.upstream.MD)。
