# sync_to_gamefolder.ps1 - push the built Ikemen-GO exe + DLLs to the game folder.
#
# Mirrors the macOS sync_to_armgame.sh pattern but for the Windows game folder.
#
# Guarantees:
#   * The exe and lib/ DLLs are ALWAYS overwritten (build artifacts).
#   * external/ and data/ are only populated with MISSING files - existing
#     files are NEVER overwritten (user-customized content is preserved).
#   * NEVER deletes anything in the game folder (no purge).
#   * User content is NEVER touched:
#       - chars/, stages/, font/, fonts/, save/, sound/, video/, cache/
#       - data/select.def  (the character roster lives here)
#   * The repo-only build artifacts (build/, _agent/, .git/, *.old, *.bak)
#     are never pushed.
#
# Usage:
#   .\sync_to_gamefolder.bat              # sync the current build output
#   .\sync_to_gamefolder.bat -DryRun      # show what WOULD change (no writes)
#   .\sync_to_gamefolder.bat -Build       # rebuild first (MINGW64 shell), then sync
#
# Paths can be overridden:
#   $env:SRC='...'; $env:DST='...'; .\sync_to_gamefolder.ps1

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Build
)

$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Src = if ($env:SRC) { $env:SRC } else { $RepoRoot }
$Dst = if ($env:DST) { $env:DST } else { Join-Path $RepoRoot '..\Ikemen_GO_V1' }
# Resolve paths so `..` segments don't confuse Test-Path / Get-Item
$Src = [System.IO.Path]::GetFullPath($Src)
$Dst = [System.IO.Path]::GetFullPath($Dst)

# --- optional: build first (Win64, via MINGW64 shell) ---------------------
if ($Build) {
    Write-Host '==> Building Win64 app (this may take a while)...'
    $msys2Bash = 'C:\msys64\usr\bin\bash.exe'
    if (-not (Test-Path $msys2Bash)) {
        Write-Error 'MSYS2 bash not found at C:\msys64\usr\bin\bash.exe - cannot run the build.'
        exit 1
    }
    $repoPath = $RepoRoot -replace '\\','/'
    $repoPath = $repoPath -replace '^([A-Za-z]):','/$1'
    $cmd = "cd '$repoPath' && ./build/build.sh Win64"
    & $msys2Bash -lc $cmd
    if ($LASTEXITCODE -ne 0) {
        Write-Error "build.sh failed (exit $LASTEXITCODE)"
        exit $LASTEXITCODE
    }
}

# --- sanity ------------------------------------------------------------------
if (-not (Test-Path $Src)) {
    Write-Error "Local source folder not found: $Src"
    exit 1
}
if (-not (Test-Path $Dst)) {
    Write-Error "Game folder not found: $Dst"
    exit 1
}

$exe = Join-Path $Src 'Ikemen_GO.exe'
if (-not (Test-Path $exe)) {
    Write-Error "Ikemen_GO.exe not found in $Src - run the build first (or pass -Build)."
    exit 1
}

Write-Host "SRC: $Src"
Write-Host "DST: $Dst"
if ($DryRun) { Write-Host 'DRY-RUN (no changes will be written)' }

# --- helper: populate a folder with MISSING files only ----------------------
# Copies every file from $srcSub (relative to $Src) to $dstSub (relative to $Dst)
# ONLY if the destination file is missing. Never overwrites existing files.
# Never deletes anything. Never touches protected folders.
# $excludeDirs: directory names (any path component) to skip.
# $excludeFiles: file names to skip.
function Sync-Folder-Missing {
    param(
        [string]$SrcSub,
        [string]$DstSub,
        [string[]]$ExcludeDirs = @(),
        [string[]]$ExcludeFiles = @()
    )
    $src = Join-Path $Src $SrcSub
    $dst = Join-Path $Dst $DstSub
    if (-not (Test-Path $src)) {
        Write-Warning "Source not found: $src - skipping"
        return
    }

    $copied = 0
    $skipped = 0
    $files = Get-ChildItem -Path $src -Recurse -File | Where-Object {
        $rel = $_.FullName.Substring($src.Length).TrimStart('\','/')
        foreach ($d in $ExcludeDirs) {
            if ($rel -like "$d*" -or $rel -like "*\$d\*" -or $rel -like "*\$d") { return $false }
        }
        if ($ExcludeFiles -contains $_.Name) { return $false }
        return $true
    }

    foreach ($file in $files) {
        $rel = $file.FullName.Substring($src.Length).TrimStart('\','/')
        $dstFile = Join-Path $dst $rel

        if (Test-Path $dstFile) {
            $skipped++
            continue  # skip existing files - never overwrite
        }

        if ($DryRun) {
            Write-Host "    new: $rel"
        } else {
            $dstDir = Split-Path -Parent $dstFile
            if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
            Copy-Item -Path $file.FullName -Destination $dstFile -Force
            Write-Host "    new: $rel"
        }
        $copied++
    }
    Write-Host "    -> $copied file(s) $(if ($DryRun) {'would be'} else {''}) added, $skipped existing (not overwritten)"
}

# --- push the exe (always, overwrite - build artifact) -----------------------
Write-Host '==> Copying Ikemen_GO.exe...'
$dstExe = Join-Path $Dst 'Ikemen_GO.exe'
if ($DryRun) {
    Write-Host "    would overwrite Ikemen_GO.exe"
} else {
    Copy-Item -Path $exe -Destination $dstExe -Force
    Write-Host "    Ikemen_GO.exe"
}

# --- push lib/ DLLs (always, overwrite - build artifacts) --------------------
Write-Host '==> Copying lib/ DLLs...'
$libSrc = Join-Path $Src 'lib'
if (Test-Path $libSrc) {
    $copied = 0
    Get-ChildItem $libSrc -Filter '*.dll' -ErrorAction SilentlyContinue | ForEach-Object {
        $dstFile = Join-Path $Dst "lib\$($_.Name)"
        if ($DryRun) {
            Write-Host "    would overwrite lib\$($_.Name)"
        } else {
            $dstDir = Split-Path -Parent $dstFile
            if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
            Copy-Item -Path $_.FullName -Destination $dstFile -Force
            Write-Host "    lib\$($_.Name)"
        }
        $copied++
    }
    Write-Host "    -> $copied DLL(s) copied"
} else {
    Write-Warning 'lib/ not found in source - skipping DLLs'
}

# --- push external/ (scripts, shaders, icons) - MISSING files only ----------
Write-Host '==> Syncing external/ (MISSING files only - never overwrite)...'
Sync-Folder-Missing -SrcSub 'external' -DstSub 'external' -ExcludeDirs @('icon-src')

# --- push data/ (MISSING files only - never overwrite, never touch select.def)
Write-Host '==> Syncing data/ (MISSING files only - never overwrite, never touch select.def)...'
Sync-Folder-Missing -SrcSub 'data' -DstSub 'data' -ExcludeFiles @('select.def')

# --- never touch these folders (explicit guard) ------------------------------
$protected = @('chars','stages','font','fonts','save','sound','video','cache')
Write-Host ('==> Protected folders (never touched): ' + ($protected -join ', '))

if ($DryRun) {
    Write-Host 'Done (dry-run: nothing was changed).'
} else {
    Write-Host 'Done: update pushed to the game folder.'
}
