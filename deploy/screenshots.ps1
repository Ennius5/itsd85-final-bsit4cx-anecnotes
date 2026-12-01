# Captures the documentation screenshots from the phone over USB (sample data only - never real learners).
# Run in a normal PowerShell window with the phone connected (USB debugging on):
#   powershell -ExecutionPolicy Bypass -File deploy\screenshots.ps1
# For each screen: open it on the phone, then press Enter (s = skip, q = quit). Existing files are kept unless retaken.
param([string]$Adb = 'D:\Astudio\SDK\platform-tools\adb.exe')

$out = Join-Path $PSScriptRoot '..\docs\screenshots'
New-Item -ItemType Directory -Force $out | Out-Null

# file name, account, what to open
$shots = @(
  @('01-sign-in',          '(signed out)', 'Sign-in screen, with the connection bar at the bottom'),
  @('02-change-password',  'adviser',      'Account menu > Change password (dialog open, fields empty)'),
  @('03-home',             'adviser',      'Home: Sections tab'),
  @('04-anecdote-form',    'adviser',      'Anecdotes > + Anecdote, with a student chosen and a description typed (do not save yet)'),
  @('05-anecdote-ai',      'adviser',      'An anecdote showing the AI category card ("AI suggestion (machine-generated)")'),
  @('06-anecdote-list',    'adviser',      'Anecdotes list'),
  @('07-seat-plan',        'adviser',      'Your section > Seat plan'),
  @('08-roll-call',        'adviser',      'Your section > Take attendance, with a few seats marked absent/late'),
  @('10-sf2-month',        'adviser',      'Your section > Export SF2 (month picker open)'),
  @('11-statistics-pie',   'guidance',     'Account menu > Statistics, Pie view'),
  @('11b-statistics-bar',  'guidance',     'Statistics, Bar view'),
  @('11c-statistics-line', 'guidance',     'Statistics, Line view'),
  @('12-correct-category', 'guidance',     'An anecdote > Change category (dialog open)'),
  @('13-resolve',          'guidance',     'An anecdote > Resolve (dialog open with a note)'),
  @('14-flag-list',        'guidance',     'Flags tab (To review)'),
  @('15-flag-detail',      'guidance',     'A flag with its AI summary'),
  @('15b-absence-flag',    'guidance',     'A consecutive-absence flag (if one exists)'),
  @('16-accounts',         'admin',        'Account menu > Manage accounts'),
  @('17-new-account',      'admin',        'Manage accounts > New account (dialog open, sample name)'),
  @('18-section-form',     'admin',        'Sections > a section > Edit section / adviser (dialog open)'),
  @('20-audit-log',        'admin',        'Account menu > Audit log'),
  @('21-offline-bar',      'adviser',      'Airplane mode ON, after saving an anecdote: bar shows "Offline - 1 waiting to sync"'),
  @('22-conflict',         'adviser',      'The Sync conflicts screen (after a conflict test), showing both versions'),
  @('23-student-card',     'guidance',     'A student with the Attendance card expanded'),
  @('24-app-lock',         'adviser',      'The "Anecnotes is locked" screen (reopen the app), before unlocking'),
  @('25-server-address',   'any',          'Pin icon on the bottom bar > Server address dialog')
)

if (-not (& $Adb get-state 2>$null)) { Write-Host 'No phone found. Connect it with USB debugging on.' -ForegroundColor Red; exit 1 }
Write-Host "Saving to $((Resolve-Path $out).Path). Use sample data only.`n"
foreach ($s in $shots) {
  $file = Join-Path $out "$($s[0]).png"
  $have = if (Test-Path $file) { ' [already have it]' } else { '' }
  Write-Host ("{0}{1}`n  account: {2}`n  open:    {3}" -f $s[0], $have, $s[1], $s[2]) -ForegroundColor Cyan
  $k = Read-Host '  Enter = capture, s = skip, q = quit'
  if ($k -eq 'q') { break }
  if ($k -eq 's') { continue }
  & $Adb shell screencap -p /sdcard/anecnotes_shot.png
  & $Adb pull /sdcard/anecnotes_shot.png $file | Out-Null
  & $Adb shell rm /sdcard/anecnotes_shot.png
  if (Test-Path $file) { Write-Host "  saved $($s[0]).png" -ForegroundColor Green } else { Write-Host '  capture failed' -ForegroundColor Red }
}
Write-Host "`nDone. Tell Claude the screenshots are in docs\screenshots."
