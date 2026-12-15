# Chihua на настоящей Windows: 12 тем оформления набора дизайна (как в Vice Me) в окне программы.
# Выбор хранит программа (app_settings.json: theme, season, skin): для каждой из 12 тем — запись в настройки, запуск,
# окно открывается в этой теме (кнопка темы называет её, линия Chihua ↔ Vice Antidetect идёт за темой, окно не белое),
# выбор пережил запуск. Потом руками: правая кнопка по кнопке темы — лист «Оформление»; карточка листа — тема
# сохраняется в настройках; обычное нажатие — следующая тема; «Настройки → Внешний вид → Оформление» открывает тот же лист.
# Снимки и итог — results/skins/, results/skins.txt.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$res = Join-Path $PWD "results"
$shots = Join-Path $res "skins"
New-Item -ItemType Directory -Force $shots | Out-Null
$fail = @()
function Note($m) { Write-Host $m; Add-Content -Encoding utf8 (Join-Path $res "skins.txt") $m }
function Check($name, $ok, $extra = "") { if ($ok) { Note "ok   $name $extra" } else { Note "FAIL $name $extra"; $script:fail += $name } }

$exe = Get-ChildItem "$env:LOCALAPPDATA","$env:ProgramFiles" -Recurse -Filter 'chihuabrowser.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $exe) { $exe = Get-ChildItem "$env:LOCALAPPDATA","$env:ProgramFiles" -Recurse -Include 'Chihua*.exe' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'uninstall|proxy|tunnel' } | Select-Object -First 1 }
if (-not $exe) { throw 'installed app not found' }
Note "program: $($exe.FullName) $((Get-Item $exe.FullName).VersionInfo.ProductVersion)"
$settings = Join-Path $env:LOCALAPPDATA 'ChihuaBrowser\settings\app_settings.json'

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class WS {
  public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int x, int y, int d, IntPtr e);
}
"@

# 12 тем: id, базовая тема, праздник, имя (русское — язык программы в проверке ru), линия
$SKINS = @(
  @('vice-night', 'vice-night', 'off', 'Vice ночь', 'vice'), @('vice-day', 'vice-day', 'off', 'Vice день', 'vice'),
  @('vice-sunset', 'vice-night', 'off', 'Vice закат', 'vice'), @('vice-ocean', 'vice-night', 'off', 'Vice океан', 'vice'),
  @('vice-noir', 'vice-night', 'off', 'Неон-нуар', 'vice'), @('vice-tropics', 'vice-day', 'off', 'Тропики', 'vice'),
  @('vice-xmas-night', 'vice-night', 'on', 'Vice: новогодняя ночь', 'vice'), @('vice-xmas-day', 'vice-day', 'on', 'Vice: новогодний день', 'vice'),
  @('dark', 'dark', 'off', 'Тёмная · Матрица', 'cloud'), @('ff7', 'ff7', 'off', 'Классика RPG', 'cloud'),
  @('xmas-night', 'dark', 'on', 'Новогодняя ночь', 'cloud'), @('xmas-day', 'light', 'on', 'Новогодний день', 'cloud'))

function Stop-App { Get-Process | Where-Object { $_.Path -eq $exe.FullName } | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep 2 }
function Read-Settings { if (Test-Path $settings) { Get-Content $settings -Raw | ConvertFrom-Json } else { [pscustomobject]@{} } }
function Write-Settings($look) {
  $j = Read-Settings
  foreach ($k in $look.Keys) { $j | Add-Member -NotePropertyName $k -NotePropertyValue $look[$k] -Force }
  New-Item -ItemType Directory -Force (Split-Path $settings) | Out-Null
  [IO.File]::WriteAllText($settings, ($j | ConvertTo-Json -Depth 10))   # UTF-8 без BOM: serde не читает BOM
}
function Start-App {
  Stop-App
  $p = Start-Process $exe.FullName -PassThru
  for ($i = 0; $i -lt 40; $i++) { Start-Sleep 1; $p.Refresh(); if ($p.HasExited -or $p.MainWindowHandle -ne 0) { break } }
  Start-Sleep 12   # страница, картинка сцены, первые кадры движения
  $p.Refresh()
  return $p
}
function Win($p) {
  $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $p.Id)
  return [System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Children, $cond)
}
function Find-Name($win, [scriptblock]$match, $tries = 10) {
  for ($i = 0; $i -lt $tries; $i++) {
    $all = $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($e in $all) { $n = $e.Current.Name; if ($n -and (& $match $n)) { return $e } }
    Start-Sleep 1
  }
  return $null
}
function Theme-Button($win) { Find-Name $win { param($n) $n.StartsWith('Тема: ') } }
# снимок окна с экрана (WebView2 рисует сам); окно не белое и не пустое: доля почти белых точек и число разных цветов
function Shot($p, $name) {
  $h = $p.MainWindowHandle
  [WS]::ShowWindow($h, 9) | Out-Null; [WS]::SetForegroundWindow($h) | Out-Null; Start-Sleep -Milliseconds 700
  $r = New-Object WS+RECT; [WS]::GetWindowRect($h, [ref]$r) | Out-Null
  $s = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $x = [Math]::Max(0, $r.L); $y = [Math]::Max(0, $r.T); $w = [Math]::Min($s.Width, $r.R) - $x; $hh = [Math]::Min($s.Height, $r.B) - $y
  if ($w -lt 50 -or $hh -lt 50) { return @{ w = $w; h = $hh; white = 100; colors = 0 } }
  $bmp = New-Object System.Drawing.Bitmap $w, $hh
  $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $w, $hh))
  $white = 0; $cols = @{}; $n = 0
  for ($yy = 40; $yy -lt $hh; $yy += 9) { for ($xx = 0; $xx -lt $w; $xx += 9) { $c = $bmp.GetPixel($xx, $yy); $n++
      if ($c.R -gt 245 -and $c.G -gt 245 -and $c.B -gt 245) { $white++ }; $cols[($c.R -shr 4) * 256 + ($c.G -shr 4) * 16 + ($c.B -shr 4)] = 1 } }
  $bmp.Save((Join-Path $shots "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
  return @{ w = $w; h = $hh; white = [Math]::Round(100.0 * $white / [Math]::Max(1, $n)); colors = $cols.Count }
}
function Mouse($el, [int]$down, [int]$up) {
  $r = $el.Current.BoundingRectangle
  [WS]::SetCursorPos([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)); Start-Sleep -Milliseconds 300
  [WS]::mouse_event($down, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 80; [WS]::mouse_event($up, 0, 0, 0, [IntPtr]::Zero)
}

# язык ru (подписи набора по-русски), без окна знакомства и предупреждения о размере окна; первый запуск — с темой
# по умолчанию (страница запоминает, что тема установки уже поставлена, и дальше выбор не трогает)
Write-Settings @{ language = 'ru'; onboarding_completed = $true; window_resize_warning_dismissed = $true; theme = 'dark'; season = 'off'; skin = 'dark' }
$p = Start-App
Start-Sleep 5

# ── 12 тем: выбор в настройках программы → запуск → окно в этой теме ──
$k = 0
foreach ($s in $SKINS) {
  $k++
  Write-Settings @{ theme = $s[1]; season = $s[2]; skin = $s[0]; season_fx = $true }
  $p = Start-App
  if ($p.HasExited) { Check "$($s[0]): program runs" $false "exit $($p.ExitCode)"; continue }
  $win = Win $p
  $btn = Theme-Button $win
  $name = if ($btn) { $btn.Current.Name } else { '' }
  Check "$($s[0]): the theme button names it" ($name.StartsWith("Тема: $($s[3])")) "'$name'"
  $title = $p.MainWindowTitle
  $want = if ($s[4] -eq 'vice') { 'Vice Antidetect' } else { 'Chihua Browser' }
  Check "$($s[0]): line by theme (window title)" ($title -eq $want) "'$title'"
  $m = Shot $p ('{0:D2}-{1}' -f $k, $s[0])
  Check "$($s[0]): window drawn" ($m.colors -gt 40 -and $m.white -lt 75) "($($m.w)x$($m.h), white $($m.white)%, colors $($m.colors))"
  $j = Read-Settings
  Check "$($s[0]): choice kept in app_settings.json after start" ($j.skin -eq $s[0] -and $j.theme -eq $s[1] -and $j.season -eq $s[2]) "skin=$($j.skin) theme=$($j.theme) season=$($j.season)"
}

# ── лист «Оформление»: правая кнопка по кнопке темы ──
Write-Settings @{ theme = 'vice-night'; season = 'off'; skin = 'vice-sunset' }
$p = Start-App
$win = Win $p
$btn = Theme-Button $win
Check 'theme button found' ($null -ne $btn) "$(if ($btn) { $btn.Current.Name })"
if ($btn) {
  [WS]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; Start-Sleep -Milliseconds 500
  Mouse $btn 0x0008 0x0010
  Start-Sleep 2
  $sheet = Find-Name $win { param($n) $n -eq 'Оформление' } 5
  Check 'right click: the sheet «Оформление» is open' ($null -ne $sheet)
  $m = Shot $p 'sheet-right-click'
  Note "     sheet: white $($m.white)%, colors $($m.colors)"
  # карточка листа: «Неон-нуар» → тема vice-night, праздник выкл, id vice-noir — в настройках программы
  $card = Find-Name $win { param($n) $n -eq 'Неон-нуар' } 5
  Check 'sheet: card «Неон-нуар»' ($null -ne $card)
  if ($card) {
    try { $card.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch { Mouse $card 0x0002 0x0004 }
    Start-Sleep 2
    $j = Read-Settings
    Check 'sheet: the choice is saved by the program' ($j.skin -eq 'vice-noir' -and $j.theme -eq 'vice-night' -and $j.season -eq 'off') "skin=$($j.skin) theme=$($j.theme) season=$($j.season)"
    $m = Shot $p 'sheet-picked-vice-noir'
  }
  # обычное нажатие — следующая тема по кругу: после «Неон-нуар» — «Тропики» (тема vice-day)
  $btn = Theme-Button $win
  if ($btn) {
    Mouse $btn 0x0002 0x0004
    Start-Sleep 2
    $j = Read-Settings
    Check 'tap: next theme, saved' ($j.skin -eq 'vice-tropics' -and $j.theme -eq 'vice-day') "skin=$($j.skin) theme=$($j.theme)"
    $m = Shot $p 'tap-next-vice-tropics'
  }
}
# выбор пережил перезапуск
$p = Start-App
$win = Win $p
$btn = Theme-Button $win
Check 'restart: theme from the sheet/tap kept' ($btn -and $btn.Current.Name.StartsWith('Тема: Тропики')) "$(if ($btn) { $btn.Current.Name })"

# ── «Настройки → Внешний вид → Оформление» открывает тот же лист ──
$gear = Find-Name $win { param($n) $n -eq 'Настройки' } 5
if ($gear) {
  try { $gear.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch { Mouse $gear 0x0002 0x0004 }
  Start-Sleep 3
  $idc = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'look-open')
  $open = $win.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $idc)
  Check 'settings: the «Оформление» item' ($null -ne $open) "$(if ($open) { $open.Current.Name })"
  $m = Shot $p 'settings-appearance'
  if ($open) {
    try { $open.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch { Mouse $open 0x0002 0x0004 }
    Start-Sleep 2
    $cards = @('Vice ночь', 'Vice день', 'Vice закат', 'Vice океан', 'Неон-нуар', 'Тропики', 'Vice: новогодняя ночь', 'Vice: новогодний день', 'Тёмная · Матрица', 'Классика RPG', 'Новогодняя ночь', 'Новогодний день')
    $seen = 0
    $all = $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($e in $all) { if ($cards -contains $e.Current.Name) { $seen++ } }
    Check 'settings: the same sheet, 12 cards' ($seen -ge 12) "$seen"
    $m = Shot $p 'settings-sheet'
  }
} else { Check 'settings button in the rail' $false }
Stop-App
# следующие шаги начинают с чистых настроек, как раньше
Remove-Item $settings -Force -ErrorAction SilentlyContinue

if ($fail.Count) { throw "12 themes check failed: $($fail -join ', ')" }
Note '12 themes: all good'
