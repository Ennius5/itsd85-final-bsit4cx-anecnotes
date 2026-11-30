# Restore an Anecnotes backup made by deploy\backup.ps1.
#
#   Test (safe, leaves the live data alone): restores into a scratch database, prints row counts
#   next to the live ones, then drops the scratch database.
#     powershell -ExecutionPolicy Bypass -File deploy\restore.ps1 -File C:\anecnotes\backups\anecnotes_2026-11-30_1800.sql -Test
#
#   Real restore (replaces the live data): stop the app first so nothing writes during the restore.
#     docker compose stop api queue
#     powershell -ExecutionPolicy Bypass -File deploy\restore.ps1 -File <dump> -Live
#     docker compose start api queue
param(
    [Parameter(Mandatory)] [string]$File,
    [switch]$Test,
    [switch]$Live
)
$ErrorActionPreference = 'Stop'
if ($Test -eq $Live) { throw 'Choose exactly one of -Test or -Live.' }
if (-not (Test-Path $File)) { throw "No such file: $File" }

$db = docker ps -q -f 'label=com.docker.compose.project=anecnotes' -f 'label=com.docker.compose.service=db'
if (-not $db) { throw 'The anecnotes database container is not running.' }

$user = (docker exec $db printenv POSTGRES_USER).Trim()
$liveDb = (docker exec $db printenv POSTGRES_DB).Trim()
$target = if ($Test) { 'anecnotes_restore_test' } else { $liveDb }
docker cp $File "${db}:/tmp/restore.sql" | Out-Null

# Arguments go to psql one by one (no shell in between), so PowerShell's quoting cannot mangle them.
function Invoke-Psql([string]$Database, [string]$Sql) {
    docker exec $db psql -U $user -d $Database -v ON_ERROR_STOP=1 -qAt -c "SET client_min_messages TO warning" -c $Sql
}

try {
    if ($Test) {
        Invoke-Psql $liveDb 'DROP DATABASE IF EXISTS anecnotes_restore_test' | Out-Null
        Invoke-Psql $liveDb 'CREATE DATABASE anecnotes_restore_test' | Out-Null
    }
    docker exec $db psql -U $user -d $target -v ON_ERROR_STOP=1 -q -o /dev/null -f /tmp/restore.sql
    if ($LASTEXITCODE -ne 0) { throw 'psql reported an error; the restore stopped.' }

    # Every table in the restored copy, so the check keeps up with new migrations.
    $tables = Invoke-Psql $target "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY 1"
    Write-Host ('{0,-20} {1,10} {2,10}' -f 'table', 'restored', 'live')
    foreach ($t in $tables) {
        $restored = Invoke-Psql $target "SELECT count(*) FROM $t" 2>$null
        $liveCount = Invoke-Psql $liveDb "SELECT count(*) FROM $t" 2>$null
        Write-Host ('{0,-20} {1,10} {2,10}' -f $t, $restored, $liveCount)
    }
    Write-Host "Restore of $(Split-Path $File -Leaf) finished at $(Get-Date -Format 'yyyy-MM-dd HH:mm')."
}
finally {
    docker exec $db rm -f /tmp/restore.sql | Out-Null
    if ($Test) { Invoke-Psql $liveDb 'DROP DATABASE IF EXISTS anecnotes_restore_test' | Out-Null }
}
