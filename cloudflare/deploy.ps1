$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$admin = $env:XT_ADMIN_TOKEN
if ([string]::IsNullOrWhiteSpace($admin) -or $admin.Length -lt 24) {
    throw "set XT_ADMIN_TOKEN to a 24+ character random value before deploying"
}

# native commands write progress to stderr; keep that from aborting the script
function Run-Npx {
    param([string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        return (& npx.cmd --yes wrangler@latest @Arguments 2>&1 | Out-String)
    }
    finally {
        $ErrorActionPreference = $prev
    }
}

Push-Location $here
try {
    Write-Host "[1/4] comprobando sesion de Cloudflare"
    $whoami = Run-Npx @("whoami")
    if ($whoami -notmatch "logged in|Account ID") {
        Write-Host "      sin sesion, abriendo login en el navegador"
        Run-Npx @("login") | Write-Host
        $whoami = Run-Npx @("whoami")
    }
    $line = ($whoami -split "`n" | Where-Object { $_ -match "logged in with|Account ID" }) -join " "
    Write-Host ("      " + $line.Trim())

    Write-Host "[2/4] desplegando worker"
    Write-Host "      ADMIN_TOKEN via secreto, no en wrangler.toml"
    $secret = $admin | & npx.cmd --yes wrangler@latest secret put ADMIN_TOKEN 2>&1 | Out-String
    if ($secret -match "error|failed") { throw "no pude guardar ADMIN_TOKEN como secreto: $secret" }
    $deploy = Run-Npx @("deploy")
    ($deploy -split "`n" | Where-Object { $_ -match "Upload|Deployed|workers\.dev|Binding|env\." }) | Write-Host
    $m = [regex]::Match($deploy, "https://[a-z0-9\-]+(\.[a-z0-9\-]+)*\.workers\.dev")
    if (-not $m.Success) { throw "no pude leer la URL del despliegue" }
    $base = $m.Value.TrimEnd("/")
    $endpoint = "$base/api/validate"
    Write-Host "[3/4] worker en $base"

    Write-Host "[4/4] importando keys.json"
    $db = Get-Content (Join-Path $root "server\keys.json") -Raw
    $headers = @{ "X-Admin-Token" = $admin }
    $res = Invoke-RestMethod -Uri "$base/api/import" -Method Post `
        -Headers $headers -ContentType "application/json; charset=utf-8" `
        -Body ([Text.Encoding]::UTF8.GetBytes($db))
    Write-Host ("      importadas {0}, total {1}" -f $res.imported, $res.keys)

    $health = Invoke-RestMethod -Uri "$base/api/health" -Method Get
    Write-Host ("      health: ok={0} keys={1}" -f $health.ok, $health.keys)

    Set-Content -Path (Join-Path $root "public_url.txt") -Value @(
        "BASE=$base"
        "ENDPOINT=$endpoint"
    ) -Encoding ASCII

    Write-Host ""
    Write-Host "ENDPOINT"
    Write-Host "  $endpoint"
    Write-Host ""
    Write-Host "siguiente paso:"
    Write-Host "  cd `"$root`""
    Write-Host "  python patch_ipa.py X-TERMINIO.ipa --url $endpoint --name `"Dxniel7 External`" -o X-TERMINIO-jvztxn-public.ipa"
    Write-Host "  python patch_ipa.py X-TERMINIO_2.0_1794958151.ipa --url $endpoint -o X-TERMINIO-2.0-jvztxn.ipa"
}
finally {
    Pop-Location
}
