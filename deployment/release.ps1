[CmdletBinding()]
param(
    [string]$Version = "",
    [string]$Notes = "",
    [switch]$Auto,
    [switch]$SkipTests,
    [switch]$AllowDirty,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  $Message" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
}

function Write-Info {
    param([string]$Message)
    Write-Host "  -> $Message" -ForegroundColor Gray
}

function Write-Ok {
    param([string]$Message)
    Write-Host "  [OK] $Message" -ForegroundColor Green
}

function Write-WarnLine {
    param([string]$Message)
    Write-Host "  [WARN] $Message" -ForegroundColor Yellow
}

function Resolve-ToolPath {
    param(
        [string]$Name,
        [string[]]$FallbackPaths = @()
    )
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    foreach ($candidate in $FallbackPaths) {
        if ($candidate -and (Test-Path $candidate)) {
            return $candidate
        }
    }
    return $null
}

function Invoke-Checked {
    param(
        [string]$Executable,
        [string[]]$Arguments,
        [string]$ErrorMessage
    )
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$ErrorMessage (exit code $LASTEXITCODE)"
    }
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $RepoRoot

$PubspecPath = Join-Path $RepoRoot "pubspec.yaml"
$RegistrantRelPath = "android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java"
$OriginalPubspecContent = $null
$PubspecModified = $false

try {
    Write-Step "1/8 Checking prerequisites (flutter, git, gh)"

    $FlutterExe = Resolve-ToolPath -Name "flutter"
    if (-not $FlutterExe) {
        throw "Flutter CLI not found on PATH."
    }
    Write-Ok "flutter: $FlutterExe"

    $GitExe = Resolve-ToolPath -Name "git"
    if (-not $GitExe) {
        throw "Git CLI not found on PATH."
    }
    Write-Ok "git: $GitExe"

    $GhExe = Resolve-ToolPath -Name "gh" -FallbackPaths @(
        "$env:ProgramFiles\GitHub CLI\gh.exe",
        "$env:LOCALAPPDATA\Programs\GitHub CLI\gh.exe"
    )
    if (-not $GhExe) {
        throw "GitHub CLI (gh) not found. Install via: winget install --id GitHub.cli"
    }
    Write-Ok "gh: $GhExe"

    & $GhExe auth status 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "GitHub CLI is not authenticated. Run: `"$GhExe`" auth login"
    }
    Write-Ok "GitHub CLI authenticated"

    Write-Step "2/8 Checking git working tree"
    $DirtyLines = & $GitExe status --porcelain
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to inspect git status."
    }

    if ($DirtyLines) {
        Write-WarnLine "Uncommitted changes detected in repository:"
        foreach ($line in $DirtyLines) {
            Write-Host "     $line" -ForegroundColor Yellow
        }
        if (-not $AllowDirty) {
            if ($Auto) {
                throw "Working tree is dirty. Commit/stash changes or re-run with -AllowDirty."
            }
            $answer = Read-Host "  Continue anyway (only pubspec.yaml will be committed)? [y/N]"
            if ($answer -notin @("y", "Y", "yes", "YES")) {
                throw "Release aborted due to uncommitted changes."
            }
        }
    } else {
        Write-Ok "Working tree is clean"
    }

    Write-Step "3/8 Determining release version"
    if (-not (Test-Path $PubspecPath)) {
        throw "pubspec.yaml not found at $PubspecPath"
    }

    $OriginalPubspecContent = [System.IO.File]::ReadAllText($PubspecPath)
    $versionMatch = [regex]::Match($OriginalPubspecContent, '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$')
    if (-not $versionMatch.Success) {
        throw "Could not parse 'version: X.Y.Z+N' from pubspec.yaml"
    }

    $curMajor = [int]$versionMatch.Groups[1].Value
    $curMinor = [int]$versionMatch.Groups[2].Value
    $curPatch = [int]$versionMatch.Groups[3].Value
    $curBuild = [int]$versionMatch.Groups[4].Value
    $CurrentVersion = "$curMajor.$curMinor.$curPatch+$curBuild"
    $DefaultNextVersion = "$curMajor.$curMinor.$($curPatch + 1)+$($curBuild + 1)"

    Write-Info "Current pubspec.yaml version: $CurrentVersion"

    $NewVersion = $Version.Trim()
    if ([string]::IsNullOrWhiteSpace($NewVersion)) {
        if ($Auto) {
            $NewVersion = $DefaultNextVersion
        } else {
            $promptInput = Read-Host "  Enter new version [default: $DefaultNextVersion]"
            if ([string]::IsNullOrWhiteSpace($promptInput)) {
                $NewVersion = $DefaultNextVersion
            } else {
                $NewVersion = $promptInput.Trim()
            }
        }
    }

    if ($NewVersion.StartsWith("v") -or $NewVersion.StartsWith("V")) {
        $NewVersion = $NewVersion.Substring(1)
    }

    $newMatch = [regex]::Match($NewVersion, '^(\d+)\.(\d+)\.(\d+)\+(\d+)$')
    if (-not $newMatch.Success) {
        throw "Invalid version format '$NewVersion'. Expected X.Y.Z+N (e.g. 0.1.3+4)."
    }

    $newBuild = [int]$newMatch.Groups[4].Value
    if ($newBuild -le $curBuild) {
        throw "Build number (+$newBuild) must be strictly greater than current (+$curBuild) for Android upgrades."
    }

    $ReleaseTag = "v$NewVersion"

    $localTag = & $GitExe tag -l $ReleaseTag
    if ($localTag) {
        throw "Git tag '$ReleaseTag' already exists locally."
    }

    $remoteTag = & $GitExe ls-remote --tags origin "refs/tags/$ReleaseTag"
    if ($LASTEXITCODE -ne 0) {
        throw "Could not query remote tags on origin."
    }
    if ($remoteTag) {
        throw "Git tag '$ReleaseTag' already exists on origin."
    }

    Write-Ok "Target release: $ReleaseTag (build +$newBuild > +$curBuild)"

    Write-Step "4/8 Preparing release notes"
    $ReleaseNotes = $Notes.Trim()
    if ([string]::IsNullOrWhiteSpace($ReleaseNotes)) {
        $lastTag = (& $GitExe describe --tags --abbrev=0 2>$null)
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($lastTag)) {
            $rawCommits = & $GitExe log "$lastTag..HEAD" --pretty=format:"- %s"
        } else {
            $rawCommits = & $GitExe log -n 10 --pretty=format:"- %s"
        }

        $filteredCommits = @()
        foreach ($commitLine in $rawCommits) {
            if (-not [string]::IsNullOrWhiteSpace($commitLine) -and ($commitLine -notmatch '^- chore\(release\):')) {
                $filteredCommits += $commitLine
            }
        }

        if ($filteredCommits.Count -gt 0) {
            $ReleaseNotes = ($filteredCommits -join "`n")
        } else {
            $ReleaseNotes = "- Bug fixes and improvements"
        }

        if (-not $Auto) {
            Write-Host "  Auto-generated release notes:" -ForegroundColor Gray
            Write-Host $ReleaseNotes -ForegroundColor White
            $customNotes = Read-Host "  Press Enter to accept, or type custom notes"
            if (-not [string]::IsNullOrWhiteSpace($customNotes)) {
                $ReleaseNotes = $customNotes.Trim()
            }
        }
    }

    $ApkRelPath = "build\app\outputs\flutter-apk\taka_tracker-$ReleaseTag-release.apk"
    $ApkFullPath = Join-Path $RepoRoot $ApkRelPath

    if ($DryRun) {
        Write-Step "DRY RUN SUMMARY (no files or git state modified)"
        Write-Info "Repo root   : $RepoRoot"
        Write-Info "Version     : $CurrentVersion -> $NewVersion"
        Write-Info "Git tag     : $ReleaseTag"
        Write-Info "APK target  : $ApkFullPath"
        Write-Info "Skip tests  : $SkipTests"
        Write-Host "  Release notes:" -ForegroundColor Gray
        Write-Host $ReleaseNotes -ForegroundColor White
        Write-Ok "Dry run completed cleanly."
        exit 0
    }

    Write-Step "5/8 Bumping pubspec.yaml & running quality checks"
    $UpdatedPubspecContent = [regex]::Replace(
        $OriginalPubspecContent,
        '(?m)^(version:\s*)\d+\.\d+\.\d+\+\d+(\s*)$',
        "`${1}$NewVersion`${2}",
        1
    )
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($PubspecPath, $UpdatedPubspecContent, $Utf8NoBom)
    $PubspecModified = $true
    Write-Ok "Updated pubspec.yaml to $NewVersion"

    Invoke-Checked -Executable $FlutterExe -Arguments @("pub", "get") -ErrorMessage "flutter pub get failed"
    Invoke-Checked -Executable $FlutterExe -Arguments @("analyze") -ErrorMessage "flutter analyze failed"

    if (-not $SkipTests) {
        Invoke-Checked -Executable $FlutterExe -Arguments @("test") -ErrorMessage "flutter test failed"
        Write-Ok "All tests passed"
    } else {
        Write-WarnLine "Skipped flutter test (-SkipTests)"
    }

    Write-Step "6/8 Building release APK"
    Invoke-Checked -Executable $FlutterExe -Arguments @("build", "apk", "--release") -ErrorMessage "flutter build apk --release failed"

    if (-not (Test-Path $ApkFullPath)) {
        throw "Expected release APK not found at $ApkFullPath"
    }

    $ApkItem = Get-Item $ApkFullPath
    $ApkSizeMB = [math]::Round($ApkItem.Length / 1MB, 2)
    Write-Ok "Built $ApkRelPath ($ApkSizeMB MB)"

    # Restore GeneratedPluginRegistrant.java if Flutter's release build modified it.
    $registrantDirty = & $GitExe status --porcelain -- $RegistrantRelPath
    if ($registrantDirty) {
        & $GitExe checkout -- $RegistrantRelPath
        Write-Info "Restored transient build changes in $RegistrantRelPath"
    }

    Write-Step "7/8 Committing version bump, tagging, and pushing"
    Invoke-Checked -Executable $GitExe -Arguments @("add", "pubspec.yaml") -ErrorMessage "git add pubspec.yaml failed"
    Invoke-Checked -Executable $GitExe -Arguments @("commit", "-m", "chore(release): bump version to $ReleaseTag") -ErrorMessage "git commit failed"
    $PubspecModified = $false

    Invoke-Checked -Executable $GitExe -Arguments @("tag", $ReleaseTag) -ErrorMessage "git tag failed"
    Invoke-Checked -Executable $GitExe -Arguments @("push", "origin", "HEAD", "--tags") -ErrorMessage "git push failed"
    Write-Ok "Pushed commit and tag $ReleaseTag to origin"

    Write-Step "8/8 Publishing GitHub Release & verifying live endpoint"
    Invoke-Checked -Executable $GhExe -Arguments @(
        "release", "create", $ReleaseTag,
        $ApkFullPath,
        "--title", "Taka Tracker $ReleaseTag",
        "--latest",
        "--notes", $ReleaseNotes
    ) -ErrorMessage "gh release create failed"

    $OriginUrl = (& $GitExe remote get-url origin).Trim()
    $RepoSlug = "Ryangom/taka_tracker"
    $slugMatch = [regex]::Match($OriginUrl, 'github\.com[:/]([^/]+/[^/.]+?)(?:\.git)?$')
    if ($slugMatch.Success) {
        $RepoSlug = $slugMatch.Groups[1].Value
    }

    $ApiUrl = "https://api.github.com/repos/$RepoSlug/releases/latest"
    $Latest = Invoke-RestMethod -Uri $ApiUrl -Headers @{ "User-Agent" = "TakaTracker-ReleaseScript" }
    if ($Latest.tag_name -ne $ReleaseTag) {
        throw "Live verification mismatch: expected tag '$ReleaseTag', got '$($Latest.tag_name)'"
    }

    $UploadedAsset = $Latest.assets | Where-Object { $_.name -eq "taka_tracker-$ReleaseTag-release.apk" } | Select-Object -First 1
    if (-not $UploadedAsset) {
        throw "Uploaded APK asset not found in live release JSON."
    }

    Write-Host ""
    Write-Ok "Release URL : $($Latest.html_url)"
    Write-Ok "APK Asset   : $($UploadedAsset.name) ($($UploadedAsset.size) bytes)"
    Write-Info "Local APK   : $ApkFullPath"
    Write-Info "Device test : adb install -r `"$ApkRelPath`""
} catch {
    Write-Host ""
    Write-Host "  [ERROR] $_" -ForegroundColor Red

    if ($PubspecModified -and ($null -ne $OriginalPubspecContent)) {
        try {
            $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($PubspecPath, $OriginalPubspecContent, $Utf8NoBom)
            Write-WarnLine "Rolled back pubspec.yaml to original version."
        } catch {
            Write-WarnLine "Could not roll back pubspec.yaml automatically."
        }
    }

    if ($GitExe) {
        try {
            $regStatus = & $GitExe status --porcelain -- $RegistrantRelPath 2>$null
            if ($regStatus) {
                & $GitExe checkout -- $RegistrantRelPath 2>$null
            }
        } catch {
            # Ignore cleanup errors.
        }
    }

    exit 1
}
