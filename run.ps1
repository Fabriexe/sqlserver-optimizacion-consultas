<#
  Ejecuta el caso completo con sqlcmd y guarda la salida en resultados.txt

  Uso (PowerShell, desde la carpeta del proyecto):
    .\run.ps1                         # SQL Server local con autenticación de Windows
    .\run.ps1 -Server ".\SQLEXPRESS"  # instancia con nombre
    .\run.ps1 -SinDatos               # no regenerar los datos (si ya corriste antes)
#>
param(
    [string]$Server = "localhost",
    [switch]$SinDatos
)

$ErrorActionPreference = "Stop"
$sqlDir = Join-Path $PSScriptRoot "sql"
$salida = Join-Path $PSScriptRoot "resultados.txt"

if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) {
    throw "No se encontró 'sqlcmd'. Instalalo desde https://learn.microsoft.com/sql/tools/sqlcmd/sqlcmd-utility o corré los scripts de la carpeta sql/ en orden desde SSMS."
}

function Invoke-Script([string]$archivo) {
    Write-Host "`n==> $archivo" -ForegroundColor Cyan
    # -E: autenticación de Windows · -C: confiar en el certificado local · -b: cortar si hay error · -f 65001: UTF-8
    & sqlcmd -S $Server -E -C -b -f 65001 -i (Join-Path $sqlDir $archivo) | Tee-Object -FilePath $salida -Append
    if ($LASTEXITCODE -ne 0) { throw "Falló $archivo (código $LASTEXITCODE)" }
}

"Ejecución: $(Get-Date -Format 'yyyy-MM-dd HH:mm') · Servidor: $Server" | Out-File $salida -Encoding utf8

if (-not $SinDatos) {
    Invoke-Script "01_esquema.sql"
    Invoke-Script "02_datos.sql"
}
Invoke-Script "03_procedimientos.sql"

# Si se reutilizan los datos, volver al punto de partida sin el índice nuevo
if ($SinDatos) {
    & sqlcmd -S $Server -E -C -b -d OptimizacionDemo -Q "DROP INDEX IF EXISTS IX_Pedidos_Fecha ON dbo.Pedidos; CREATE INDEX IX_PedidoItems_PedidoId ON dbo.PedidoItems (PedidoId) WITH (DROP_EXISTING = ON);" | Out-Null
}

Invoke-Script "05_benchmark.sql"   # antes de los índices
Invoke-Script "04_indices.sql"
Invoke-Script "05_benchmark.sql"   # después de los índices

Write-Host "`nListo. La salida completa quedó en $salida" -ForegroundColor Green
