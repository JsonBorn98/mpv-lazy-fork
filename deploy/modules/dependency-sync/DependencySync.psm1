Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$supportPath = [System.IO.Path]::GetFullPath((Join-Path -Path $PSScriptRoot -ChildPath '..\..\DeploySupport.ps1'))
. $supportPath

function Get-DependencySyncDefaultCachePath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LeafName
    )

    $base = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $env:LOCALAPPDATA
    }
    else {
        [System.IO.Path]::GetTempPath()
    }

    return Join-Path -Path $base -ChildPath ("mpv-lazy-dependency-sync\{0}" -f $LeafName)
}

function Get-ManifestAddonEntry {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [Parameter(Mandatory = $true)]
        [string]$AddonId
    )

    if (-not ($Manifest.PSObject.Properties.Name -contains 'addons')) {
        throw "Manifest does not define addons, so addon '$AddonId' cannot be resolved."
    }

    foreach ($addon in @($Manifest.addons)) {
        if ([string]$addon.id -eq $AddonId) {
            return $addon
        }
    }

    throw "Addon '$AddonId' was not found in manifest."
}

function Get-ManifestDependencyBundleEntry {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [Parameter(Mandatory = $true)]
        [string]$BundleId
    )

    if (-not ($Manifest.PSObject.Properties.Name -contains 'dependencyBundles')) {
        throw "Manifest does not define dependencyBundles, so bundle '$BundleId' cannot be resolved."
    }

    foreach ($bundle in @($Manifest.dependencyBundles)) {
        if ([string]$bundle.id -eq $BundleId) {
            return $bundle
        }
    }

    throw "Dependency bundle '$BundleId' was not found in manifest."
}

function Get-DependencyBundleIds {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [string[]]$BundleIds
    )

    if ($BundleIds -and @($BundleIds).Count -gt 0) {
        return @($BundleIds | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    }

    if (-not ($Manifest.PSObject.Properties.Name -contains 'dependencyBundles')) {
        return @()
    }

    return @(
        @($Manifest.dependencyBundles) |
        Where-Object { $_.default -eq $true } |
        ForEach-Object { [string]$_.id }
    )
}

function Get-DependencyBundleSourceLayer {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [Parameter(Mandatory = $true)]
        [string]$SourceLayerId
    )

    if (-not ($Manifest.PSObject.Properties.Name -contains 'sourceLayers')) {
        throw "Manifest does not define sourceLayers, so source layer '$SourceLayerId' cannot be resolved."
    }

    foreach ($layer in @($Manifest.sourceLayers)) {
        if ([string]$layer.id -eq $SourceLayerId) {
            return $layer
        }
    }

    throw "Source layer '$SourceLayerId' was not found in manifest."
}

function Assert-DependencyChecksumIfAvailable {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ArchivePath,
        [string]$ExpectedSha256,
        [switch]$SkipChecksum
    )

    if ($SkipChecksum) {
        return
    }

    if ([string]::IsNullOrWhiteSpace($ExpectedSha256)) {
        Write-Warning "No SHA256 was configured for '$ArchivePath'; checksum verification was skipped."
        return
    }

    $normalizedExpectedSha = $ExpectedSha256.ToLowerInvariant()
    $actualSha = Get-FileSha256 -Path $ArchivePath
    if ($actualSha -ne $normalizedExpectedSha) {
        throw "SHA256 mismatch for '$ArchivePath'. Expected '$normalizedExpectedSha', got '$actualSha'."
    }
}

function Download-DependencyRemoteFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,
        [Parameter(Mandatory = $true)]
        [string]$DestinationDirectory,
        [string]$PreferredFileName
    )

    $resolvedDestinationDirectory = Resolve-AbsolutePath -Path $DestinationDirectory
    if (-not (Test-Path -LiteralPath $resolvedDestinationDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $resolvedDestinationDirectory -Force | Out-Null
    }

    $fileName = if (-not [string]::IsNullOrWhiteSpace($PreferredFileName)) {
        $PreferredFileName
    }
    else {
        try {
            [System.IO.Path]::GetFileName(([System.Uri]$Url).AbsolutePath)
        }
        catch {
            ''
        }
    }

    if ([string]::IsNullOrWhiteSpace($fileName)) {
        $fileName = 'download-{0}.bin' -f [Guid]::NewGuid().ToString('N')
    }

    $destinationPath = Join-Path -Path $resolvedDestinationDirectory -ChildPath $fileName
    Invoke-WebRequest -Uri $Url -OutFile $destinationPath -MaximumRedirection 10
    return $destinationPath
}

function Resolve-DependencyBasePackageRoot {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [string]$SelectedPackageId,
        [string]$ExplicitBaseArchive,
        [string]$ExplicitBaseDirectory,
        [string]$ExplicitBaseUrl,
        [string]$EffectiveDownloadCacheDir,
        [switch]$SkipChecksum
    )

    $packageId = if (-not [string]::IsNullOrWhiteSpace($SelectedPackageId)) { $SelectedPackageId } else { [string]$Manifest.defaultPackage }
    $package = Get-ManifestPackage -Manifest $Manifest -PackageId $packageId

    if (-not [string]::IsNullOrWhiteSpace($ExplicitBaseDirectory)) {
        return [PSCustomObject]@{
            Package = $package
            Root    = Resolve-ExtractedBaseRoot -CandidateRoot $ExplicitBaseDirectory
            Source  = 'directory'
        }
    }

    $archivePath = $null
    if (-not [string]::IsNullOrWhiteSpace($ExplicitBaseArchive)) {
        $archivePath = Resolve-AbsolutePath -Path $ExplicitBaseArchive
    }
    else {
        $effectiveUrl = if (-not [string]::IsNullOrWhiteSpace($ExplicitBaseUrl)) { $ExplicitBaseUrl } else { [string]$package.downloadUrl }
        if ([string]::IsNullOrWhiteSpace($effectiveUrl) -or [string]$package.archiveType -eq 'manual') {
            $releaseHint = if ($package.PSObject.Properties.Name -contains 'downloadPageUrl') { [string]$package.downloadPageUrl } else { [string]$package.notes }
            throw "The selected base package '$packageId' does not have a direct archive URL configured. Download it manually from '$releaseHint' and rerun with -BaseArchive or -BaseDirectory."
        }

        $preferredName = if (-not [string]::IsNullOrWhiteSpace([string]$package.assetName)) { [string]$package.assetName } else { $null }
        $archivePath = Download-DependencyRemoteFile -Url $effectiveUrl -DestinationDirectory $EffectiveDownloadCacheDir -PreferredFileName $preferredName
        Assert-DependencyChecksumIfAvailable -ArchivePath $archivePath -ExpectedSha256 ([string]$package.sha256) -SkipChecksum:$SkipChecksum
    }

    $extractRoot = New-TempDirectory -Prefix 'mpv-lazy-base'
    Expand-ArchiveWithFallbacks -ArchivePath $archivePath -Destination $extractRoot -ArchiveType ([string]$package.archiveType) -ExtractorHint ([string]$package.extractorHint)

    return [PSCustomObject]@{
        Package = $package
        Root    = Resolve-ExtractedBaseRoot -CandidateRoot $extractRoot
        Source  = if (-not [string]::IsNullOrWhiteSpace($ExplicitBaseArchive)) { 'archive' } else { 'download' }
    }
}

function Resolve-DependencyAddonOverlayRoots {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [string[]]$SelectedAddonIds,
        [string[]]$ExplicitAddonArchives,
        [string[]]$ExplicitAddonDirectories,
        [string[]]$ExplicitAddonUrls,
        [string]$EffectiveDownloadCacheDir,
        [switch]$SkipChecksum
    )

    $overlayRoots = @()

    foreach ($directory in @($ExplicitAddonDirectories)) {
        if ([string]::IsNullOrWhiteSpace($directory)) {
            continue
        }

        $overlayRoots += Resolve-OverlayRoot -CandidateRoot $directory
    }

    foreach ($archive in @($ExplicitAddonArchives)) {
        if ([string]::IsNullOrWhiteSpace($archive)) {
            continue
        }

        $extractRoot = New-TempDirectory -Prefix 'mpv-lazy-addon'
        $resolvedArchive = Resolve-AbsolutePath -Path $archive
        Expand-ArchiveWithFallbacks -ArchivePath $resolvedArchive -Destination $extractRoot -ArchiveType $null -ExtractorHint 'Pass -AddonDirectory if your add-on is already extracted.'
        $overlayRoots += Resolve-OverlayRoot -CandidateRoot $extractRoot
    }

    foreach ($url in @($ExplicitAddonUrls)) {
        if ([string]::IsNullOrWhiteSpace($url)) {
            continue
        }

        $archivePath = Download-DependencyRemoteFile -Url $url -DestinationDirectory $EffectiveDownloadCacheDir
        Assert-DependencyChecksumIfAvailable -ArchivePath $archivePath -ExpectedSha256 '' -SkipChecksum:$SkipChecksum

        $extractRoot = New-TempDirectory -Prefix 'mpv-lazy-addon'
        Expand-ArchiveWithFallbacks -ArchivePath $archivePath -Destination $extractRoot -ArchiveType $null -ExtractorHint 'Pass -AddonDirectory if your add-on is already extracted.'
        $overlayRoots += Resolve-OverlayRoot -CandidateRoot $extractRoot
    }

    foreach ($addonId in @($SelectedAddonIds)) {
        if ([string]::IsNullOrWhiteSpace($addonId)) {
            continue
        }

        $addon = Get-ManifestAddonEntry -Manifest $Manifest -AddonId $addonId
        if ([string]$addon.archiveType -eq 'manual' -or [string]::IsNullOrWhiteSpace([string]$addon.downloadUrl)) {
            $hint = if ($addon.PSObject.Properties.Name -contains 'downloadPageUrl') { [string]$addon.downloadPageUrl } else { [string]$addon.notes }
            throw "Addon '$addonId' does not yet have a direct archive URL configured. Download it from '$hint' and rerun with -AddonArchive."
        }

        $preferredName = if (-not [string]::IsNullOrWhiteSpace([string]$addon.assetName)) { [string]$addon.assetName } else { $null }
        $archivePath = Download-DependencyRemoteFile -Url ([string]$addon.downloadUrl) -DestinationDirectory $EffectiveDownloadCacheDir -PreferredFileName $preferredName
        Assert-DependencyChecksumIfAvailable -ArchivePath $archivePath -ExpectedSha256 ([string]$addon.sha256) -SkipChecksum:$SkipChecksum

        $extractRoot = New-TempDirectory -Prefix 'mpv-lazy-addon'
        Expand-ArchiveWithFallbacks -ArchivePath $archivePath -Destination $extractRoot -ArchiveType ([string]$addon.archiveType) -ExtractorHint ([string]$addon.extractorHint)
        $overlayRoots += Resolve-OverlayRoot -CandidateRoot $extractRoot
    }

    return @($overlayRoots | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
}

function Copy-DependencyFileIfMissing {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourcePath,
        [Parameter(Mandatory = $true)]
        [string]$TargetPath,
        [switch]$Force
    )

    $targetDir = Split-Path -Parent $TargetPath
    if (-not [string]::IsNullOrWhiteSpace($targetDir) -and -not (Test-Path -LiteralPath $targetDir -PathType Container)) {
        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    }

    if ((Test-Path -LiteralPath $TargetPath -PathType Leaf) -and -not $Force) {
        return $false
    }

    Copy-Item -LiteralPath $SourcePath -Destination $TargetPath -Force
    return $true
}

function Sync-DependencySourceLayer {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourceRoot,
        [Parameter(Mandatory = $true)]
        [string]$TargetRoot,
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Layer,
        [switch]$Force
    )

    $entries = @(Get-SourceLayerEntries -SourceRoot $SourceRoot -Layer $Layer)
    $copied = @()
    $skipped = @()

    foreach ($entry in $entries) {
        $destinationPath = Join-Path -Path $TargetRoot -ChildPath (Convert-ToPlatformPath -Path ([string]$entry.TargetRelativePath))
        if (Copy-DependencyFileIfMissing -SourcePath $entry.SourcePath -TargetPath $destinationPath -Force:$Force) {
            $copied += [string]$entry.TargetRelativePath
        }
        else {
            $skipped += [string]$entry.TargetRelativePath
        }
    }

    return [PSCustomObject]@{
        LayerId = [string]$Layer.id
        Copied  = @($copied)
        Skipped = @($skipped)
    }
}

function Sync-DependencyOverlayRoot {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourceRoot,
        [Parameter(Mandatory = $true)]
        [string]$TargetRoot,
        [switch]$Force
    )

    $resolvedSourceRoot = Resolve-OverlayRoot -CandidateRoot $SourceRoot
    $copied = @()
    $skipped = @()

    foreach ($file in Get-ChildItem -LiteralPath $resolvedSourceRoot -Recurse -File -Force) {
        $relativePath = Get-NormalizedRelativePath -Path (Get-RelativePath -BasePath $resolvedSourceRoot -Path $file.FullName)
        $destinationPath = Join-Path -Path $TargetRoot -ChildPath (Convert-ToPlatformPath -Path $relativePath)
        if (Copy-DependencyFileIfMissing -SourcePath $file.FullName -TargetPath $destinationPath -Force:$Force) {
            $copied += $relativePath
        }
        else {
            $skipped += $relativePath
        }
    }

    return [PSCustomObject]@{
        SourceRoot = $resolvedSourceRoot
        Copied     = @($copied)
        Skipped    = @($skipped)
    }
}

function Resolve-DependencyBundleTargets {
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [string[]]$BundleIds
    )

    $effectiveBundleIds = Get-DependencyBundleIds -Manifest $Manifest -BundleIds $BundleIds
    $resolved = @()

    foreach ($bundleId in @($effectiveBundleIds)) {
        if ([string]::IsNullOrWhiteSpace($bundleId)) {
            continue
        }

        $bundle = Get-ManifestDependencyBundleEntry -Manifest $Manifest -BundleId $bundleId
        $resolved += $bundle
    }

    return @($resolved)
}

function Invoke-DependencySync {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Resolve', 'Repair')]
        [string]$Mode,
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Manifest,
        [string]$SourceRoot,
        [string]$TargetDir,
        [string]$PackageId,
        [string]$BaseArchive,
        [string]$BaseDirectory,
        [string]$BaseUrl,
        [string[]]$AddonIds,
        [string[]]$AddonArchive,
        [string[]]$AddonDirectory,
        [string[]]$AddonUrl,
        [string[]]$DependencyBundleIds,
        [string]$DownloadCacheDir,
        [switch]$Force,
        [switch]$NoChecksum
    )

    $effectiveDownloadCacheDir = if ([string]::IsNullOrWhiteSpace($DownloadCacheDir)) {
        Get-DependencySyncDefaultCachePath -LeafName 'downloads'
    }
    else {
        Resolve-AbsolutePath -Path $DownloadCacheDir
    }

    if (-not (Test-Path -LiteralPath $effectiveDownloadCacheDir -PathType Container)) {
        New-Item -ItemType Directory -Path $effectiveDownloadCacheDir -Force | Out-Null
    }

    if ($Mode -eq 'Resolve') {
        $resolvedBase = $null
        if (-not [string]::IsNullOrWhiteSpace($BaseArchive) -or -not [string]::IsNullOrWhiteSpace($BaseDirectory) -or -not [string]::IsNullOrWhiteSpace($BaseUrl)) {
            $resolvedBase = Resolve-DependencyBasePackageRoot -Manifest $Manifest -SelectedPackageId $PackageId -ExplicitBaseArchive $BaseArchive -ExplicitBaseDirectory $BaseDirectory -ExplicitBaseUrl $BaseUrl -EffectiveDownloadCacheDir $effectiveDownloadCacheDir -SkipChecksum:$NoChecksum
        }

        $overlayRoots = Resolve-DependencyAddonOverlayRoots -Manifest $Manifest -SelectedAddonIds $AddonIds -ExplicitAddonArchives $AddonArchive -ExplicitAddonDirectories $AddonDirectory -ExplicitAddonUrls $AddonUrl -EffectiveDownloadCacheDir $effectiveDownloadCacheDir -SkipChecksum:$NoChecksum

        return [PSCustomObject]@{
            BasePackage    = $resolvedBase
            OverlayRoots   = @($overlayRoots)
            DownloadCache  = $effectiveDownloadCacheDir
            DependencyIds  = @(Resolve-DependencyBundleTargets -Manifest $Manifest -BundleIds $DependencyBundleIds | ForEach-Object { [string]$_.id })
        }
    }

    if ([string]::IsNullOrWhiteSpace($TargetDir)) {
        throw "Repair mode requires -TargetDir."
    }
    if ([string]::IsNullOrWhiteSpace($SourceRoot)) {
        throw "Repair mode requires -SourceRoot."
    }

    $resolvedTargetDir = Resolve-AbsolutePath -Path $TargetDir
    if (-not (Test-Path -LiteralPath $resolvedTargetDir -PathType Container)) {
        throw "Target directory not found: $resolvedTargetDir"
    }

    $resolvedSourceRoot = Resolve-AbsolutePath -Path $SourceRoot
    if (-not (Test-Path -LiteralPath $resolvedSourceRoot -PathType Container)) {
        throw "Source root not found: $resolvedSourceRoot"
    }

    $bundleTargets = @(Resolve-DependencyBundleTargets -Manifest $Manifest -BundleIds $DependencyBundleIds)
    $bundleResults = @()
    $copyCount = 0
    $skipCount = 0
    $hasExplicitAddonInput = (
        (-not [string]::IsNullOrWhiteSpace(($AddonIds -join ''))) -or
        (-not [string]::IsNullOrWhiteSpace(($AddonArchive -join ''))) -or
        (-not [string]::IsNullOrWhiteSpace(($AddonDirectory -join ''))) -or
        (-not [string]::IsNullOrWhiteSpace(($AddonUrl -join '')))
    )

    if ($bundleTargets.Count -eq 0 -and $Manifest.PSObject.Properties.Name -contains 'dependencyBundles') {
        $bundleTargets = @(Resolve-DependencyBundleTargets -Manifest $Manifest -BundleIds ($Manifest.dependencyBundles | Where-Object { $_.default -eq $true } | ForEach-Object { [string]$_.id }))
    }

    foreach ($bundle in @($bundleTargets)) {
        if ($bundle.kind -eq 'sourceLayer') {
            $sourceLayerId = [string]$bundle.sourceLayerId
            $layer = Get-DependencyBundleSourceLayer -Manifest $Manifest -SourceLayerId $sourceLayerId
            if ($PSCmdlet.ShouldProcess($resolvedTargetDir, "Repair source layer '$sourceLayerId'")) {
                $result = Sync-DependencySourceLayer -SourceRoot $resolvedSourceRoot -TargetRoot $resolvedTargetDir -Layer $layer -Force:$Force
                $bundleResults += $result
                $copyCount += @($result.Copied).Count
                $skipCount += @($result.Skipped).Count
            }
            continue
        }

        if ($bundle.kind -eq 'addon') {
            $addonId = [string]$bundle.addonId
            $resolvedOverlayRoots = Resolve-DependencyAddonOverlayRoots -Manifest $Manifest -SelectedAddonIds @($addonId) -ExplicitAddonArchives @() -ExplicitAddonDirectories @() -ExplicitAddonUrls @() -EffectiveDownloadCacheDir $effectiveDownloadCacheDir -SkipChecksum:$NoChecksum
            foreach ($overlayRoot in @($resolvedOverlayRoots)) {
                if ($PSCmdlet.ShouldProcess($resolvedTargetDir, "Repair addon '$addonId'")) {
                    $result = Sync-DependencyOverlayRoot -SourceRoot $overlayRoot -TargetRoot $resolvedTargetDir -Force:$Force
                    $bundleResults += $result
                    $copyCount += @($result.Copied).Count
                    $skipCount += @($result.Skipped).Count
                }
            }
            continue
        }

        throw "Unsupported dependency bundle kind '$($bundle.kind)' for bundle '$($bundle.id)'."
    }

    if ($hasExplicitAddonInput) {
        $resolvedOverlayRoots = Resolve-DependencyAddonOverlayRoots -Manifest $Manifest -SelectedAddonIds $AddonIds -ExplicitAddonArchives $AddonArchive -ExplicitAddonDirectories $AddonDirectory -ExplicitAddonUrls $AddonUrl -EffectiveDownloadCacheDir $effectiveDownloadCacheDir -SkipChecksum:$NoChecksum
        foreach ($overlayRoot in @($resolvedOverlayRoots)) {
            if ($PSCmdlet.ShouldProcess($resolvedTargetDir, "Repair overlay from '$overlayRoot'")) {
                $result = Sync-DependencyOverlayRoot -SourceRoot $overlayRoot -TargetRoot $resolvedTargetDir -Force:$Force
                $bundleResults += $result
                $copyCount += @($result.Copied).Count
                $skipCount += @($result.Skipped).Count
            }
        }
    }

    return [PSCustomObject]@{
        TargetDir    = $resolvedTargetDir
        SourceRoot   = $resolvedSourceRoot
        BundleCount  = $bundleResults.Count
        CopiedCount  = $copyCount
        SkippedCount = $skipCount
        Results      = @($bundleResults)
        DownloadCache = $effectiveDownloadCacheDir
    }
}

Export-ModuleMember -Function Invoke-DependencySync
