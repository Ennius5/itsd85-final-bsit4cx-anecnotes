# Back up the Anecnotes database (requirement D2/D4).
#
#   powershell -ExecutionPolicy Bypass -File deploy\backup.ps1            # into C:\anecnotes\backups
#   powershell -ExecutionPolicy Bypass -File deploy\backup.ps1 -Keep 30
#
# Writes a plain-SQL dump (with DROP ... IF EXISTS, so it restores over an existing database) named
# anecnotes_YYYY-MM-DD_HHmm.sql and deletes all but the newest -Keep dumps. Schedule it daily with
# the Task Scheduler command in docs/deployment.md. Backups contain personal data: keep the folder
# on this machine (or encrypted media) and never commit it.
param(
    [string]$Dir = 'C:\anecnotes\backups',
    [int]$Keep = 14
)
$ErrorActionPreference = 'Stop'

$db = docker ps -q -f 'label=com.docker.compose.project=anecnotes' -f 'label=com.docker.compose.service=db'
if (-not $db) { throw 'The anecnotes database container is not running. Start Docker Desktop first.' }

New-Item -ItemType Directory -Force $Dir | Out-Null
$name = 'anecnotes_{0}.sql' -f (Get-Date -Format 'yyyy-MM-dd_HHmm')
$file = Join-Path $Dir $name

# pg_dump writes inside the container; docker cp copies the bytes unchanged.
docker exec $db sh -c "pg_dump -U `"`$POSTGRES_USER`" -d `"`$POSTGRES_DB`" --clean --if-exists --no-owner -f /tmp/$name"
if ($LASTEXITCODE -ne 0) { throw 'pg_dump failed.' }
docker cp "${db}:/tmp/$name" $file | Out-Null
docker exec $db rm -f "/tmp/$name" | Out-Null

$size = (Get-Item $file).Length
if ($size -lt 1000) { throw "The dump is suspiciously small ($size bytes): $file" }
Write-Host ("Backup written: {0} ({1:N0} KB)" -f $file, ($size / 1KB))

Get-ChildItem $Dir -Filter 'anecnotes_*.sql' | Sort-Object Name -Descending | Select-Object -Skip $Keep |
    ForEach-Object { Remove-Item $_.FullName; Write-Host "Removed old backup $($_.Name)" }
