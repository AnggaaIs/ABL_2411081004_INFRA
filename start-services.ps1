param(
  [string[]]$Services = @(
    "eureka",
    "gateway",
    "auth",
    "produk",
    "pelanggan",
    "order",
    "order-read",
    "mail"
  )
)

$projectRoot = $PSScriptRoot
$validServices = @("eureka", "gateway", "auth", "produk", "pelanggan", "order", "order-read", "mail")

foreach ($service in $Services) {
  if ($service -notin $validServices) {
    Write-Error "Service '$service' tidak dikenal. Pilih: $($validServices -join ', ')"
    exit 1
  }

  $servicePath = Join-Path $projectRoot $service
  $mavenWrapper = Join-Path $servicePath "mvnw.cmd"
  if (-not (Test-Path $mavenWrapper)) {
    Write-Error "Maven wrapper tidak ditemukan: $mavenWrapper"
    exit 1
  }

  Write-Host "Starting $service..."
  $command = "Set-Location -LiteralPath '$servicePath'; .\mvnw.cmd spring-boot:run"
  Start-Process -FilePath "powershell.exe" `
    -ArgumentList @("-NoExit", "-Command", $command) `
    -WorkingDirectory $servicePath

  # Beri waktu proses Eureka untuk mulai sebelum service lain mendaftar.
  if ($service -eq "eureka") {
    Start-Sleep -Seconds 8
  }
}

Write-Host "Selesai membuka terminal service: $($Services -join ', ')"
Write-Host "Pastikan MySQL dan RabbitMQ sudah berjalan terlebih dahulu."
