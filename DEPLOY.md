# DEPLOY

本仓库的部署目标是：在一个现有 mpv / mpv-lazy 运行目录上，先补齐个人版需要的依赖，再叠加个人配置。推荐把 mpv 本体交给 Scoop 或上游包维护，本仓库只负责个人配置层、模型层、可选附加包、缓存清理和回滚。

## 快速开始

Scoop 已安装 mpv 时：

```powershell
.\bootstrap.ps1 -ScoopApp mpv
```

显式指定运行目录：

```powershell
.\bootstrap.ps1 -TargetDir C:\Path\To\Mpv
```

默认配置源是当前 fork：

```text
https://github.com/JsonBorn98/mpv-lazy-fork.git
```

需要使用当前本地工作树时，传空字符串：

```powershell
.\bootstrap.ps1 -ScoopApp mpv -ConfigRepoUrl ''
```

## 已有运行目录

更新配置层和模型层：

```powershell
.\deploy.ps1 -Action Update -TargetDir C:\Path\To\Mpv
```

只修复缺失依赖，不做完整更新：

```powershell
.\deploy.ps1 -Action Repair -TargetDir C:\Path\To\Mpv
```

`Repair` 默认同步 manifest 中标记为默认的 dependency bundle，目前是模型层。它只补缺失文件；如需覆盖已有文件，显式加 `-Force`。

叠加本地下载的附加包：

```powershell
.\deploy.ps1 `
  -Action Repair `
  -TargetDir C:\Path\To\Mpv `
  -AddonArchive C:\Downloads\mpv-lazy-vsNV.7z
```

更新时叠加已解压目录：

```powershell
.\deploy.ps1 `
  -Action Update `
  -TargetDir C:\Path\To\Mpv `
  -OverlayDirectories C:\Temp\mpv-lazy-vsNV
```

## 基础包模式

不依赖 Scoop 时，可以从上游基础包构建一个目标目录：

```powershell
.\bootstrap.ps1 `
  -TargetDir D:\Apps\mpv-lazy-personal `
  -BaseArchive C:\Downloads\mpv-lazy.7z
```

也可以指向已解压目录：

```powershell
.\bootstrap.ps1 `
  -TargetDir D:\Apps\mpv-lazy-personal `
  -BaseDirectory C:\Temp\mpv-lazy
```

## 可选附加包

`vsNV` 是可选的上游 CUDA / TensorRT / NV 滤镜补充包。当前 manifest 记录了 release 页面和 bundle 名称，但没有写死可直下 URL。

推荐方式是手动下载后传入：

```powershell
.\bootstrap.ps1 `
  -ScoopApp mpv `
  -AddonArchive C:\Downloads\mpv-lazy-vsNV.7z
```

如果以后拿到稳定直链，只改 `deploy/manifest.json`：

1. 填写对应项的 `downloadUrl`。
2. 填写实际 `sha256`。
3. 确认 `archiveType` 是 `zip` 或 `7z`。

之后即可使用：

```powershell
.\bootstrap.ps1 -ScoopApp mpv -AddonIds playkit-20260210-vsnv
```

## 缓存和回滚

清理运行时缓存：

```powershell
.\deploy.ps1 -Action ClearCache -TargetDir C:\Path\To\Mpv
```

清理范围：

- `portable_config/_cache`
- `portable_config/saved-props.json`
- `vs-plugins/models/**/*.engine`
- `vs-plugins/models/**/*.engine.cache`

查看状态和备份：

```powershell
.\deploy.ps1 -Action Status -TargetDir C:\Path\To\Mpv
```

回滚到最近备份：

```powershell
.\deploy.ps1 -Action Rollback -TargetDir C:\Path\To\Mpv
```

回滚到指定备份：

```powershell
.\deploy.ps1 `
  -Action Rollback `
  -TargetDir C:\Path\To\Mpv `
  -BackupId 20260420-153000
```

备份目录位于：

```text
<TargetDir>._backups\<timestamp>
```

默认保留最近 2 份备份，可在 `deploy/manifest.json` 的 `backupPolicy.retain` 修改。

## Manifest 结构

`deploy/manifest.json` 是部署数据源：

- `packages`: 上游基础包版本。
- `addons`: 可选附加包，例如 `vsNV`。
- `dependencyBundles`: `Repair` 使用的依赖集合。
- `sourceLayers`: 从仓库同步到目标目录的配置层和模型层。
- `cacheRules`: 清缓存与同步排除规则。
- `backupPolicy`: 回滚备份保留策略。

## 安全注意

- `deploy.ps1` 会拒绝把仓库根目录或其子目录作为目标目录。
- `-NoChecksum` 会跳过 SHA256 校验，仅在可信来源下使用。
- `installer/` 下的注册表和文件关联脚本需要管理员权限，非 shell 集成任务不要运行。
- 选择 `noVS` 基础包时，VS 脚本和模型是否能工作取决于目标目录是否已补齐 VS 运行时。
