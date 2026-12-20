#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Reference URLs from release v1.0.0:
#   ${BASE_URL}/vpn-tool-darwin-amd64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-darwin-arm64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-linux-amd64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-linux-arm64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-windows-amd64-v${VERSION}.zip
#   ${BASE_URL}/SHA256SUMS.txt

$Repo = "jdjdhdh82727/vpn-tool-node"
$Version = if ($env:VPN_TOOL_VERSION) { $env:VPN_TOOL_VERSION } else { "1.0.0" }
$Tag = "v$Version"
$BaseUrl = if ($env:VPN_TOOL_BASE_URL) { $env:VPN_TOOL_BASE_URL } else { "https://github.com/$Repo/releases/download/$Tag" }

$Archive = "vpn-tool-windows-amd64-v$Version.zip"
$ArchiveUrl = "$BaseUrl/$Archive"
$SumsUrl = "$BaseUrl/SHA256SUMS.txt"

$TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("vpn-tool-" + [System.Guid]::NewGuid().ToString("N"))
$InstallDir = if ($env:VPN_TOOL_INSTALL_DIR) { $env:VPN_TOOL_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA "Programs\vpn-tool" }

New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null

try {
  $ArchivePath = Join-Path $TmpDir $Archive
  $SumsPath = Join-Path $TmpDir "SHA256SUMS.txt"

  Write-Host "Downloading $ArchiveUrl..."
  Invoke-WebRequest -Uri $ArchiveUrl -OutFile $ArchivePath -UseBasicParsing

  Write-Host "Downloading $SumsUrl..."
  Invoke-WebRequest -Uri $SumsUrl -OutFile $SumsPath -UseBasicParsing

  $ExpectedHash = $null
  foreach ($line in Get-Content $SumsPath) {
    if ($line -match "^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$") {
      $hash = $Matches[1].ToLowerInvariant()
      $name = $Matches[2].TrimStart("./")
      if ($name -eq $Archive) {
        $ExpectedHash = $hash
        break
      }
    }
  }

  if ($ExpectedHash) {
    $ActualHash = (Get-FileHash -Path $ArchivePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($ActualHash -ne $ExpectedHash) {
      throw "Checksum mismatch for $Archive. Expected: $ExpectedHash, Actual: $ActualHash"
    }
    Write-Host "Verified SHA256 for $Archive"
  } else {
    Write-Warning "No SHA256 entry for $Archive in SHA256SUMS.txt; skipping checksum verification."
  }

  $ExtractDir = Join-Path $TmpDir "extracted"
  Expand-Archive -Path $ArchivePath -DestinationPath $ExtractDir -Force

  $ExeFile = Get-ChildItem -Path $ExtractDir -Recurse -File -Filter "*.exe" | Select-Object -First 1
  if (-not $ExeFile) {
    throw "No .exe binary found inside $Archive."
  }

  $DestExe = Join-Path $InstallDir "vpn-tool.exe"
  Move-Item -Path $ExeFile.FullName -Destination $DestExe -Force

  $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
  $PathParts = if ($UserPath) { $UserPath.Split(";") } else { @() }
  if ($PathParts -notcontains $InstallDir) {
    $NewPath = if ($UserPath) { "$UserPath;$InstallDir" } else { $InstallDir }
    [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
    Write-Host "Added $InstallDir to User PATH (restart terminal to pick up)."
  }

  Write-Host "Installed vpn-tool $Tag to $DestExe"
}
finally {
  if (Test-Path $TmpDir) {
    Remove-Item -Recurse -Force $TmpDir
  }
}
