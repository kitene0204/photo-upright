# 폰 사진 세우기.ps1
# USB로 연결한 안드로이드 폰의 "누운 세로 사진"을 화질 손실 없이 세워서 폰의 원래 자리에 다시 넣는다.
# 네이버 카페·밴드처럼 사진 회전 정보를 무시하는 곳에 올려도 똑바로 보이게 하려는 것.
# 순서: 누운 사진 찾기 → 그 사진만 컴퓨터로 복사(원본 백업) → 돌리기 → 확인 → 폰에 덮어쓰기
param([switch]$LoadOnly)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase
$Img = 'System.Windows.Media.Imaging'

function Pause-End($msg) { if ($msg) { Write-Host $msg }; Read-Host '엔터를 누르면 창이 닫힙니다' | Out-Null; exit }

function Get-Orientation($path) {
  $fs = [IO.File]::OpenRead($path)
  try {
    $dec = New-Object "$Img.JpegBitmapDecoder"($fs, [Windows.Media.Imaging.BitmapCreateOptions]::DelayCreation, [Windows.Media.Imaging.BitmapCacheOption]::None)
    try { $o = $dec.Frames[0].Metadata.GetQuery('/app1/ifd/{ushort=274}') } catch { $o = $null }
    if ($o) { return [int]$o } else { return 1 }
  } finally { $fs.Close() }
}

function Get-Size($path) {
  $fs = [IO.File]::OpenRead($path)
  try {
    $dec = New-Object "$Img.JpegBitmapDecoder"($fs, [Windows.Media.Imaging.BitmapCreateOptions]::None, [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    return @($dec.Frames[0].PixelWidth, $dec.Frames[0].PixelHeight)
  } finally { $fs.Close() }
}

# 사진 뒤에 붙어 있는 덧붙임 자료(삼성 모션 포토의 동영상 등)를 꺼낸다. 없으면 길이 0.
function Get-Trailer($path) {
  $b = [IO.File]::ReadAllBytes($path)
  $i = 2
  while ($i + 1 -lt $b.Length) {
    if ($b[$i] -ne 0xFF) { $i = [Array]::IndexOf($b, [byte]0xFF, $i); if ($i -lt 0) { break }; continue }
    $m = $b[$i + 1]
    if ($m -eq 0xFF) { $i++; continue }
    if ($m -eq 0xD9) { $n = $b.Length - ($i + 2); $t = New-Object byte[] $n; [Array]::Copy($b, $i + 2, $t, 0, $n); return ,$t }
    if ($m -eq 0x00 -or $m -eq 0x01 -or ($m -ge 0xD0 -and $m -le 0xD8)) { $i += 2; continue }
    if ($i + 3 -ge $b.Length) { break }
    $i += 2 + ($b[$i + 2] * 256) + $b[$i + 3]
  }
  return ,(New-Object byte[] 0)
}

function Save-Rotated($src, $dst, $o) {
  $deg = @{3 = 180; 6 = 90; 8 = 270}[$o]
  $rot = @{3 = 'Rotate180'; 6 = 'Rotate90'; 8 = 'Rotate270'}[$o]
  $fs = [IO.File]::OpenRead($src)
  try {
    $dec = New-Object "$Img.JpegBitmapDecoder"($fs, [Windows.Media.Imaging.BitmapCreateOptions]'PreservePixelFormat,IgnoreColorProfile', [Windows.Media.Imaging.BitmapCacheOption]::None)
    $f = $dec.Frames[0]
    $meta = $f.Metadata.Clone()
    $meta.SetQuery('/app1/ifd/{ushort=274}', [uint16]1)
    if ($meta.ContainsQuery('/app1/thumb')) { $meta.RemoveQuery('/app1/thumb') }
    $thumb = $null
    if ($f.Thumbnail) { $thumb = New-Object "$Img.TransformedBitmap"($f.Thumbnail, (New-Object Windows.Media.RotateTransform($deg))) }
    $enc = New-Object "$Img.JpegBitmapEncoder"
    $enc.Rotation = [Windows.Media.Imaging.Rotation]$rot
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($f, $thumb, $meta, $f.ColorContexts))
    $os = [IO.File]::Create($dst)
    try { $enc.Save($os) } finally { $os.Close() }
  } finally { $fs.Close() }
  $tail = Get-Trailer $src
  if ($tail.Length) {
    $os = [IO.File]::Open($dst, [IO.FileMode]::Append)
    try { $os.Write($tail, 0, $tail.Length) } finally { $os.Close() }
  }
}

# 돌리고 크기를 확인한다. 이상하면 오류.
function Convert-Upright($src, $dst, $o) {
  $before = Get-Size $src
  Save-Rotated $src $dst $o
  $after = Get-Size $dst
  $expect = if ($o -eq 3) { $before } else { @($before[1], $before[0]) }
  if ($after[0] -ne $expect[0] -or $after[1] -ne $expect[1]) { throw '돌린 결과가 이상해서 건너뜀' }
  [IO.File]::SetLastWriteTime($dst, [IO.File]::GetLastWriteTime($src))
}

if ($LoadOnly) { return }

[Console]::OutputEncoding = [Text.Encoding]::UTF8

# adb 찾기
$adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
if (-not $adb) {
  $adb = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Google.PlatformTools*\platform-tools\adb.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $adb) { Pause-End 'adb 프로그램을 찾지 못했어요. (Google Platform Tools 설치가 필요해요)' }

# adb의 안내 문구(stderr)는 오류로 보지 않고, 성공 여부는 종료 코드로 판단한다
function Adb {
  $ErrorActionPreference = 'Continue'
  $out = & $adb -s $script:Serial @args
  if ($LASTEXITCODE -ne 0) { throw "폰 명령 실패: $($args -join ' ') $out" }
  return $out
}
function Q($p) { "'" + $p.Replace("'", "'\''") + "'" }

# 1) 폰 찾기
while ($true) {
  $ErrorActionPreference = 'Continue'
  $lines = @(& $adb devices -l | Where-Object { $_ -match '^\S+\s+(device|unauthorized|offline)\b' })
  $ErrorActionPreference = 'Stop'
  $ready = @($lines | Where-Object { $_ -match '^\S+\s+device\b' })
  if ($ready.Count) { break }
  Write-Host ''
  if ($lines.Count) {
    Write-Host '폰 화면에 뜬 "USB 디버깅을 허용하시겠습니까?"에서 [허용]을 눌러 주세요.' -ForegroundColor Yellow
  } else {
    Write-Host '폰이 안 보여요. 처음 한 번만 아래처럼 켜 주세요.' -ForegroundColor Yellow
    Write-Host '  1. 설정 > 휴대전화 정보 > 소프트웨어 정보 > "빌드번호"를 7번 누르기'
    Write-Host '  2. 설정 > 개발자 옵션 > "USB 디버깅" 켜기'
    Write-Host '  3. USB 케이블을 뽑았다가 다시 꽂고, 폰 화면에서 [허용]'
  }
  if ((Read-Host '준비되면 엔터 (그만하려면 q)') -eq 'q') { exit }
}
$pick = 0
if ($ready.Count -gt 1) {
  for ($i = 0; $i -lt $ready.Count; $i++) { Write-Host "  $($i + 1). $($ready[$i])" }
  $pick = [int](Read-Host '어느 폰인가요? (번호)') - 1
}
$script:Serial = ($ready[$pick] -split '\s+')[0]

# 2) 폰에 등록된 누운 사진 목록
Write-Host '폰에서 누운 사진을 찾는 중...'
$rows = Adb shell "content query --uri content://media/external/images/media --projection orientation:_data"
$lying = @(foreach ($r in $rows) {
  if ($r -match '^Row: \d+ orientation=(90|180|270), _data=(.+\.jpe?g)\s*$') { $Matches[2] }
})
if (-not $lying.Count) { Pause-End '누운 사진이 없어요.' }

$groups = @($lying | Group-Object { $_.Substring(0, $_.LastIndexOf('/')) } | Sort-Object Name)
Write-Host ''
Write-Host '누운 사진이 있는 폴더:'
for ($i = 0; $i -lt $groups.Count; $i++) {
  Write-Host ("  {0,3}. {1,5}장  {2}" -f ($i + 1), $groups[$i].Count, ($groups[$i].Name -replace '^/storage/emulated/0/', ''))
}
Write-Host ''
$answer = (Read-Host '세울 폴더 번호 (여러 개는 1,3 처럼 / 전부는 a / 그만은 q)').Trim()
if ($answer -eq 'q' -or -not $answer) { exit }
$chosen = if ($answer -eq 'a') { $groups } else {
  @($answer -split '[,\s]+' | Where-Object { $_ -match '^\d+$' -and [int]$_ -ge 1 -and [int]$_ -le $groups.Count } | ForEach-Object { $groups[[int]$_ - 1] })
}
$files = @($chosen | ForEach-Object { $_.Group })
if (-not $files.Count) { Pause-End '고른 폴더가 없어서 멈췄어요.' }
if ((Read-Host "$($files.Count)장을 세워서 폰 사진을 바꿉니다. 계속할까요? (y/n)") -ne 'y') { Pause-End '아무것도 바꾸지 않았어요.' }

# 3) 백업 → 돌리기 → 덮어쓰기
$backup = Join-Path ([Environment]::GetFolderPath('MyPictures')) ("폰 사진 세우기 백업\" + (Get-Date -Format 'yyyy-MM-dd_HHmmss'))
$work = Join-Path $env:TEMP ('phone-upright-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $work | Out-Null
$done = 0; $skipped = 0; $failed = @(); $i = 0
foreach ($remote in $files) {
  $i++
  Write-Progress -Activity '사진 세우는 중' -Status "$i / $($files.Count)" -PercentComplete ($i * 100 / $files.Count)
  $rel = ($remote -replace '^/storage/(emulated/0/)?', '').Replace('/', '\')
  $local = Join-Path $backup $rel
  $out = Join-Path $work 'out.jpg'
  $tmpRemote = "$remote.upright-tmp"
  try {
    New-Item -ItemType Directory -Force (Split-Path $local) | Out-Null
    Adb pull -a $remote $local | Out-Null
    $o = Get-Orientation $local
    if ($o -notin 3, 6, 8) { Remove-Item -LiteralPath $local; $skipped++; continue }
    Convert-Upright $local $out $o
    Adb push $out $tmpRemote | Out-Null
    $size = [string](Adb shell "stat -c %s $(Q $tmpRemote)")
    if ([long]$size.Trim() -ne (Get-Item -LiteralPath $out).Length) { throw '폰에 다 옮겨지지 않았어요' }
    Adb shell "mv -f $(Q $tmpRemote) $(Q $remote)" | Out-Null
    Adb shell "am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d $(Q ('file://' + [uri]::EscapeUriString($remote)))" | Out-Null
    $done++
  } catch {
    $failed += "${remote}: $_"
    try { Adb shell "rm -f $(Q $tmpRemote)" | Out-Null } catch {}
  }
}
Write-Progress -Activity '사진 세우는 중' -Completed
Remove-Item -Recurse -Force $work

Write-Host ''
Write-Host '===== 끝났어요 =====' -ForegroundColor Green
Write-Host "세운 사진: $done 장"
if ($skipped) { Write-Host "이미 똑바른 사진: $skipped 장 (그대로)" }
if ($failed.Count) {
  Write-Host "건너뛴 사진: $($failed.Count) 장" -ForegroundColor Red
  $failed | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
}
if ($done) { Write-Host "원본은 여기 있어요: $backup" }
Pause-End ''
