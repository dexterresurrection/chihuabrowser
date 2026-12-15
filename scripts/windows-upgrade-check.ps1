# Новая версия поверх выложенной (как обновляются люди): выложенный установщик Chihua — из общего списка загрузок
# (downloads.json, сумма SHA-256 сверяется), тихая установка, первый запуск, выбор человека в настройках (тема Vice день,
# язык, своя настройка); затем установщик этой сборки поверх. Проверка: та же программа и папка, новая версия, одна
# запись удаления, настройки и тема на месте, окно открывается в теме человека (12 тем: Vice день) и линии Vice Antidetect.
# То же для линии Vice Antidetect (выложенный Vice Antidetect → эта сборка Vice Antidetect, тема Vice ночь).
# В конце настройки убираются — следующие шаги начинают с чистой программы, как раньше. Итог — results/upgrade.txt.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$res = Join-Path $PWD "results"
New-Item -ItemType Directory -Force $res | Out-Null
$fail = @()
function Note($m) { Write-Host $m; Add-Content -Encoding utf8 (Join-Path $res "upgrade.txt") $m }
function Check($name, $ok, $extra = "") { if ($ok) { Note "ok   $name $extra" } else { Note "FAIL $name $extra"; $script:fail += $name } }
function Find-App {
  $e = Get-ChildItem "$env:LOCALAPPDATA","$env:ProgramFiles" -Recurse -Filter 'chihuabrowser.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $e) { $e = Get-ChildItem "$env:LOCALAPPDATA","$env:ProgramFiles" -Recurse -Include 'Chihua*.exe' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'uninstall|proxy|tunnel' } | Select-Object -First 1 }
  return $e
}
function Entries {
  $out = @()
  foreach ($r in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall') {
    Get-ChildItem $r -ErrorAction SilentlyContinue | ForEach-Object {
      $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
      if ($p.DisplayName -match 'Chihua|Miami|Vice Antidetect') { $out += [pscustomobject]@{ Key = $_.PSChildName; Name = $p.DisplayName; Version = $p.DisplayVersion } }
    }
  }
  return $out
}
$settings = Join-Path $env:LOCALAPPDATA 'ChihuaBrowser\settings\app_settings.json'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
$bnd = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds

# выложенная версия
$list = Invoke-RestMethod -Headers @{ 'User-Agent' = 'chihua-ci' } 'https://github.com/dexterresurrection/cloudvpn-downloads/releases/download/manifest/downloads.json'
$prod = $list.products.chihua
$file = $prod.files | Where-Object { $_.name -like 'ChihuaBrowser-Setup-*.exe' } | Select-Object -First 1
Note "published: chihua $($prod.version), $($file.name)"
$old = Join-Path $env:RUNNER_TEMP $file.name
Invoke-WebRequest $file.github -OutFile $old
Check 'published installer: SHA-256 as in the download list' ((Get-FileHash $old -Algorithm SHA256).Hash.ToLower() -eq $file.sha256.ToLower())
$new = Get-ChildItem installer -Filter 'Chihua*.exe' | Select-Object -First 1
Note "this build: $($new.Name) $((Get-Item $new.FullName).VersionInfo.ProductVersion)"

Start-Process $old -ArgumentList '/S' -Wait
$exe = Find-App
if (-not $exe) { throw 'the published version did not install' }
$v0 = (Get-Item $exe.FullName).VersionInfo.ProductVersion
Note "installed: $($exe.FullName) $v0"
$p = Start-Process $exe.FullName -PassThru
Start-Sleep 25
Check 'published version runs' (-not $p.HasExited)
Get-Process | Where-Object { $_.Path -eq $exe.FullName } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 3

# выбор человека в выложенной версии: тема «Vice · день», язык, своя настройка
$j = if (Test-Path $settings) { Get-Content $settings -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
foreach ($kv in @(@('theme', 'vice-day'), @('language', 'ru'), @('disable_auto_updates', $true), @('onboarding_completed', $true), @('window_resize_warning_dismissed', $true))) {
  $j | Add-Member -NotePropertyName $kv[0] -NotePropertyValue $kv[1] -Force
}
New-Item -ItemType Directory -Force (Split-Path $settings) | Out-Null
[IO.File]::WriteAllText($settings, ($j | ConvertTo-Json -Depth 10))

# эта сборка поверх
Start-Process $new.FullName -ArgumentList '/S' -Wait
$exe2 = Find-App
Check 'same program and folder' ($exe2 -and $exe2.FullName -eq $exe.FullName) "$($exe2.FullName)"
$v1 = (Get-Item $exe2.FullName).VersionInfo.ProductVersion
$want = (Get-Content package.json -Raw | ConvertFrom-Json).version
Check 'new version installed' ($v1 -ne $v0 -and "$v1".StartsWith($want)) "$v0 -> $v1 (want $want)"
$en = @(Entries)
Check 'one uninstall entry' ($en.Count -eq 1 -and $en[0].Key -eq 'Chihua') (($en | ForEach-Object { "$($_.Key)=$($_.Name) $($_.Version)" }) -join '; ')
$j = Get-Content $settings -Raw | ConvertFrom-Json
Check 'settings kept' ($j.theme -eq 'vice-day' -and $j.language -eq 'ru' -and $j.disable_auto_updates -eq $true) "theme=$($j.theme) language=$($j.language)"

$p = Start-Process $exe2.FullName -PassThru
for ($i = 0; $i -lt 40; $i++) { Start-Sleep 1; $p.Refresh(); if ($p.HasExited -or $p.MainWindowHandle -ne 0) { break } }
Start-Sleep 14
$p.Refresh()
Check 'new version runs' (-not $p.HasExited)
if (-not $p.HasExited) {
  $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $p.Id)
  $win = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Children, $cond)
  $name = ''
  for ($i = 0; $i -lt 10 -and -not $name; $i++) {
    foreach ($e in $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {
      if ($e.Current.Name -and $e.Current.Name.StartsWith('Тема: ')) { $name = $e.Current.Name; break }
    }
    if (-not $name) { Start-Sleep 1 }
  }
  Check 'the theme of the person: Vice день (12 themes)' ($name.StartsWith('Тема: Vice день')) "'$name'"
  Check 'line by theme: Vice Antidetect' ($p.MainWindowTitle -eq 'Vice Antidetect') "'$($p.MainWindowTitle)'"
  $bmp = New-Object System.Drawing.Bitmap $bnd.Width, $bnd.Height
  [System.Drawing.Graphics]::FromImage($bmp).CopyFromScreen($bnd.Location, [System.Drawing.Point]::Empty, $bnd.Size)
  $bmp.Save((Join-Path $res 'upgrade.png'))
  $j = Get-Content $settings -Raw | ConvertFrom-Json
  Check 'settings kept after the first start' ($j.theme -eq 'vice-day' -and $j.language -eq 'ru') "theme=$($j.theme)"
}
Get-Process | Where-Object { $_.Path -eq $exe2.FullName } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 2

# ── линия Vice Antidetect: человек с выложенным Vice Antidetect ставит эту сборку Vice Antidetect ──
# программа удаляется (её данные остаются, как у человека), ставится выложенный Vice Antidetect, потом эта сборка поверх
$un = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Chihua','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Chihua' -ErrorAction SilentlyContinue | Select-Object -First 1).UninstallString
if ($un) {
  $unExe = $un.Trim('"')
  if ($un.StartsWith('"')) { $unExe = $un.Substring(1, $un.IndexOf('"', 1) - 1) }
  Start-Process $unExe -ArgumentList '/S' -Wait
  for ($i = 0; $i -lt 60 -and (Test-Path $exe2.FullName); $i++) { Start-Sleep 1 }
}
Check 'Vice: the program removed before the published Vice Antidetect' (-not (Test-Path $exe2.FullName))
$fileV = $list.products.miami.files | Where-Object { $_.name -like 'ViceAntidetect-Setup-*.exe' } | Select-Object -First 1
Note "published: miami $($list.products.miami.version), $($fileV.name)"
$oldV = Join-Path $env:RUNNER_TEMP $fileV.name
Invoke-WebRequest $fileV.github -OutFile $oldV
Check 'Vice: published installer SHA-256 as in the download list' ((Get-FileHash $oldV -Algorithm SHA256).Hash.ToLower() -eq $fileV.sha256.ToLower())
Start-Process $oldV -ArgumentList '/S' -Wait
$exeV = Find-App
$vv0 = (Get-Item $exeV.FullName).VersionInfo.ProductVersion
Note "installed: $($exeV.FullName) $vv0"
$p = Start-Process $exeV.FullName -PassThru
Start-Sleep 25
Check 'Vice: published version runs' (-not $p.HasExited)
Get-Process | Where-Object { $_.Path -eq $exeV.FullName } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 3
$j = Get-Content $settings -Raw | ConvertFrom-Json
Note "Vice: theme after the first start of the published version: $($j.theme)"
$j | Add-Member -NotePropertyName theme -NotePropertyValue 'vice-night' -Force
[IO.File]::WriteAllText($settings, ($j | ConvertTo-Json -Depth 10))
$newV = Get-ChildItem installer -Filter 'Vice_Antidetect*.exe' | Select-Object -First 1
Start-Process $newV.FullName -ArgumentList '/S' -Wait
$exeV2 = Find-App
Check 'Vice: same program and folder' ($exeV2 -and $exeV2.FullName -eq $exeV.FullName) "$($exeV2.FullName)"
$vv1 = (Get-Item $exeV2.FullName).VersionInfo.ProductVersion
Check 'Vice: new version installed' ($vv1 -ne $vv0 -and "$vv1".StartsWith($want)) "$vv0 -> $vv1"
$b = Join-Path $exeV2.DirectoryName 'brand.json'
Check 'Vice: brand.json of the line' ((Test-Path $b) -and ((Get-Content $b -Raw) -match '"vice"'))
$en = @(Entries)
Check 'Vice: one uninstall entry named Vice Antidetect' ($en.Count -eq 1 -and $en[0].Name -eq 'Vice Antidetect') (($en | ForEach-Object { "$($_.Key)=$($_.Name) $($_.Version)" }) -join '; ')
$p = Start-Process $exeV2.FullName -PassThru
for ($i = 0; $i -lt 40; $i++) { Start-Sleep 1; $p.Refresh(); if ($p.HasExited -or $p.MainWindowHandle -ne 0) { break } }
Start-Sleep 14
$p.Refresh()
Check 'Vice: new version runs' (-not $p.HasExited)
if (-not $p.HasExited) {
  $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $p.Id)
  $win = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Children, $cond)
  $name = ''
  for ($i = 0; $i -lt 10 -and -not $name; $i++) {
    foreach ($e in $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {
      if ($e.Current.Name -and $e.Current.Name.StartsWith('Тема: ')) { $name = $e.Current.Name; break }
    }
    if (-not $name) { Start-Sleep 1 }
  }
  Check 'Vice: the theme of the person: Vice ночь' ($name.StartsWith('Тема: Vice ночь')) "'$name'"
  Check 'Vice: window title Vice Antidetect' ($p.MainWindowTitle -eq 'Vice Antidetect') "'$($p.MainWindowTitle)'"
  $bmp = New-Object System.Drawing.Bitmap $bnd.Width, $bnd.Height
  [System.Drawing.Graphics]::FromImage($bmp).CopyFromScreen($bnd.Location, [System.Drawing.Point]::Empty, $bnd.Size)
  $bmp.Save((Join-Path $res 'upgrade-vice.png'))
}
Get-Process | Where-Object { $_.Path -eq $exeV2.FullName } | Stop-Process -Force -ErrorAction SilentlyContinue
Get-Process msedgewebview2 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 3
Remove-Item $settings -Force -ErrorAction SilentlyContinue
# данные WebView2 программы (localStorage: «тема установки линии уже поставлена») — следующие шаги начинают как на чистой
# машине: проверка Vice Antidetect ждёт тему установки при первом запуске линии Vice
$wvs = @(Get-ChildItem $env:LOCALAPPDATA -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'com.chihuabrowser*' } |
  ForEach-Object { Join-Path $_.FullName 'EBWebView' } | Where-Object { Test-Path $_ })
Note "WebView2 data: $($wvs -join '; ')"
foreach ($wv in $wvs) {
  for ($i = 0; $i -lt 5 -and (Test-Path $wv); $i++) { Remove-Item $wv -Recurse -Force -ErrorAction SilentlyContinue; if (Test-Path $wv) { Start-Sleep 2 } }
  Check 'clean WebView2 data after the check' (-not (Test-Path $wv)) $wv
}

if ($fail.Count) { throw "upgrade check failed: $($fail -join ', ')" }
Note 'upgrade over the published version: all good'
