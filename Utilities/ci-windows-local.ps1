# Local run of the Windows job of the CI (.github/workflows/app.yml) on a
# Windows 10/11 machine: the same build script (.github/ci/build-app.sh, in
# Git Bash) with Visual Studio 2022, Ninja, Qt 6.11.3, NSIS and ccache; the
# package is installed silently and smoke tested.
#
# In a PowerShell run as administrator (the first time installs the tools,
# about 10 GB, and enables long paths):
#
#   Set-ExecutionPolicy -Scope Process Bypass
#   .\ci-windows-local.ps1                       # branch slicerastro-app-2.0
#   .\ci-windows-local.ps1 -Branch main -Jobs 16
#
# Work folder: C:\W (short: the superbuild of 3D Slicer exceeds the 260
# characters of the Windows paths otherwise). Package: C:\W\app\packages.
# A first build takes several hours; ccache (C:\W\ccache) makes the next ones
# faster. Excluding C:\W from Microsoft Defender scans speeds up the build.
param(
  [string]$Branch = "slicerastro-app-2.0",
  [string]$Work = "C:\W",
  [int]$Jobs = 0,
  [switch]$SkipTools
)
$ErrorActionPreference = "Stop"

function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" +
              [Environment]::GetEnvironmentVariable("Path", "User")
}

if (-not $SkipTools) {
  Write-Host "== tools (winget)"
  $packages = "Git.Git", "Kitware.CMake", "Ninja-build.Ninja", "Python.Python.3.12", "NSIS.NSIS", "Ccache.Ccache"
  foreach ($id in $packages) {
    winget install --id $id -e --silent --accept-source-agreements --accept-package-agreements | Out-Null
  }
  # the C++ compiler (MSVC v143) and the Windows SDK, as on the windows-2022 runners
  winget install --id Microsoft.VisualStudio.2022.BuildTools -e --silent --accept-source-agreements `
    --accept-package-agreements --override "--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended" | Out-Null
  # paths longer than 260 characters (Python, CTK)
  New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem" -Name LongPathsEnabled `
    -Value 1 -PropertyType DWORD -Force | Out-Null
  Refresh-Path
}

Write-Host "== Qt 6.11.3 (aqtinstall)"
if (-not (Test-Path "C:\Qt\6.11.3\msvc2022_64\lib\cmake\Qt6")) {
  # (Qt 6.11 on Windows: the development version of aqtinstall, as the CI)
  python -m pip install -q "git+https://github.com/miurahr/aqtinstall.git@4c759852b1108cc801d8e24979136b895b5155d4"
  python -m aqt install-qt windows desktop 6.11.3 win64_msvc2022_64 -m qt5compat qtscxml qtmultimedia -O C:\Qt
}

Write-Host "== clone $Branch"
New-Item -ItemType Directory -Force -Path "$Work\ccache" | Out-Null
if (Test-Path "$Work\S") { Remove-Item -Recurse -Force "$Work\S" }
git clone -q --depth 1 --branch $Branch https://github.com/Punzo/SlicerAstroApp.git "$Work\S"
git -C "$Work\S" log --oneline -1

Write-Host "== Visual Studio environment"
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
cmd /c "`"$vs\VC\Auxiliary\Build\vcvars64.bat`" > nul && set" | ForEach-Object {
  if ($_ -match "^(.*?)=(.*)$") { Set-Item -Path "env:$($matches[1])" -Value $matches[2] }
}

Write-Host "== build, package and smoke test"
$env:CMAKE_GENERATOR = "Ninja"
$env:CCACHE_DIR = "$Work\ccache"
$env:CCACHE_MAXSIZE = "20G"
$env:Qt6_DIR = "C:/Qt/6.11.3/msvc2022_64/lib/cmake/Qt6"
if ($Jobs -gt 0) { $env:JOBS = "$Jobs" }
$workUnix = $Work -replace "\\", "/"
& "$env:ProgramFiles\Git\bin\bash.exe" -c "set -o pipefail; cd '$workUnix' && S/.github/ci/build-app.sh S '$workUnix/app' 2>&1 | tee '$workUnix/build.log'"
if ($LASTEXITCODE -ne 0) { throw "build failed: $Work\build.log" }
Write-Host "== done: $(Get-ChildItem "$Work\app\packages" -Name)"
