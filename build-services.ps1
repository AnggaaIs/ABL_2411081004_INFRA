param(
  [string[]]$Services
)

$ErrorActionPreference = "Stop"
$projectRoot = $PSScriptRoot

# Service = folder yang punya pom.xml. Tidak perlu daftar manual lagi.
$allServices = Get-ChildItem $projectRoot -Directory |
  Where-Object { Test-Path (Join-Path $_.FullName "pom.xml") } |
  Select-Object -ExpandProperty Name

$target = if ($Services) { $Services } else { $allServices }

foreach ($service in $target) {
  if ($service -notin $allServices) {
    throw "Service '$service' tidak dikenal. Pilih: $($allServices -join ', ')"
  }

  Write-Host "Building $service..."
  & (Join-Path $projectRoot "$service\mvnw.cmd") -B -f (Join-Path $projectRoot "$service\pom.xml") clean package -DskipTests
  if ($LASTEXITCODE -ne 0) {
    throw "Build $service gagal dengan exit code $LASTEXITCODE"
  }
}

Write-Host "Build selesai. JAR tersedia di folder target masing-masing service."
