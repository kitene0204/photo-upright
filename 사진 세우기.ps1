# 사진 세우기.ps1
# 사진 폴더에서 "누운 세로 사진"만 골라 화질 손실 없이 똑바로 세운다. (Picture Manager에서도 세로로 보이게)
# 사용법: 폴더(또는 사진 파일)를 "사진 세우기.bat" 위로 끌어다 놓는다. 여러 개 가능, 하위 폴더까지 모두 찾는다.
# 안전장치: 돌린 결과를 임시 파일로 먼저 만들고, 가로·세로 크기가 맞을 때만 원본과 바꾼다. 이상하면 원본 그대로 둔다.
#           파일 날짜(만든 날짜·수정한 날짜)는 원래대로 유지한다.
#           예전 버전이 만든 "세우기전 백업" 폴더 안의 사진은 건드리지 않는다.
$Folders = @($args)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase
$Img = 'System.Windows.Media.Imaging'

# 새 버전 확인: GitHub의 version.txt와 내 version.txt를 비교해 더 높으면 알려 준다. 인터넷이 안 되거나 실패하면 조용히 넘어간다.
$Version = '1.0'
try {
  $vf = Join-Path $PSScriptRoot 'version.txt'
  if (Test-Path $vf) { $Version = (Get-Content $vf -Raw).Trim() }
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $latest = (Invoke-WebRequest 'https://raw.githubusercontent.com/kitene0204/photo-upright/main/version.txt' -UseBasicParsing -TimeoutSec 3).Content.Trim()
  if ([version]$latest -gt [version]$Version) {
    Write-Host ''
    Write-Host "★ 새 버전($latest)이 나왔어요. (지금 $Version)" -ForegroundColor Yellow
    Write-Host '  https://github.com/kitene0204/photo-upright 에서 Code → Download ZIP 으로 받아 덮어쓰세요.' -ForegroundColor Yellow
    Write-Host ''
  }
} catch { }

function Pause-End($msg) { if ($msg) { Write-Host $msg }; Read-Host '엔터를 누르면 창이 닫힙니다' | Out-Null; exit }

# 사진의 회전 정보(1=정상, 3=거꾸로, 6=오른쪽으로 누움, 8=왼쪽으로 누움)를 읽는다
function Get-Orientation($path) {
  $fs = [IO.File]::OpenRead($path)
  try {
    $dec = New-Object "$Img.JpegBitmapDecoder"($fs, [Windows.Media.Imaging.BitmapCreateOptions]::DelayCreation, [Windows.Media.Imaging.BitmapCacheOption]::None)
    try { $o = $dec.Frames[0].Metadata.GetQuery('/app1/ifd/{ushort=274}') } catch { $o = $null }
    if ($o) { return [int]$o } else { return 1 }
  } finally { $fs.Close() }
}

# 사진의 가로·세로 크기
function Get-Size($path) {
  $fs = [IO.File]::OpenRead($path)
  try {
    $dec = New-Object "$Img.JpegBitmapDecoder"($fs, [Windows.Media.Imaging.BitmapCreateOptions]::None, [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    return @($dec.Frames[0].PixelWidth, $dec.Frames[0].PixelHeight)
  } finally { $fs.Close() }
}

# 사진 정보 안의 "돌려서 보여 주세요" 표시를 "그대로"로 바꾸고, 크기 기록을 고친다.
# 돌아가지 않은 작은 미리보기 그림은 연결을 끊는다.
function Repair-Exif($path, $w, $h) {
  $b = [IO.File]::ReadAllBytes($path)
  $at = -1
  for ($i = 2; $i -lt [Math]::Min($b.Length - 6, 65536); $i++) {
    if ($b[$i] -eq 0x45 -and $b[$i+1] -eq 0x78 -and $b[$i+2] -eq 0x69 -and $b[$i+3] -eq 0x66 -and $b[$i+4] -eq 0 -and $b[$i+5] -eq 0) { $at = $i; break }
  }
  if ($at -lt 0) { throw '사진 정보를 찾지 못해 건너뜀' }
  $t = $at + 6
  $le = $b[$t] -eq 0x49

  function U16($o) { if ($le) { [int]$b[$o] + 256 * $b[$o+1] } else { 256 * $b[$o] + [int]$b[$o+1] } }
  function U32($o) { if ($le) { (U16 $o) + 65536 * (U16 ($o+2)) } else { 65536 * (U16 $o) + (U16 ($o+2)) } }
  function Put($o, $v, $n) {
    for ($k = 0; $k -lt $n; $k++) {
      $shift = if ($le) { 8 * $k } else { 8 * ($n - 1 - $k) }
      $b[$o + $k] = [byte](($v -shr $shift) -band 255)
    }
  }
  function Set-Entry($e, $v) { if ((U16 ($e+2)) -eq 3) { Put ($e+8) $v 2 } else { Put ($e+8) $v 4 } }

  $ifd = $t + (U32 ($t+4))
  $count = U16 $ifd
  $sub = 0
  for ($k = 0; $k -lt $count; $k++) {
    $e = $ifd + 2 + 12 * $k
    $tag = U16 $e
    if ($tag -eq 274) { Set-Entry $e 1 }
    if ($tag -eq 0x8769) { $sub = $t + (U32 ($e+8)) }
  }
  Put ($ifd + 2 + 12 * $count) 0 4
  if ($sub) {
    $count = U16 $sub
    for ($k = 0; $k -lt $count; $k++) {
      $e = $sub + 2 + 12 * $k
      $tag = U16 $e
      if ($tag -eq 0xA002) { Set-Entry $e $w }
      if ($tag -eq 0xA003) { Set-Entry $e $h }
    }
  }
  [IO.File]::WriteAllBytes($path, $b)
}

# 화질 손실 없이(다시 압축하지 않고) 사진을 돌려서 새 파일로 저장한다.
# 가로·세로가 16으로 나누어떨어지지 않는 사진은 가장자리가 몇 화소(최대 15) 잘린다.
function Save-Rotated($src, $dst, $o) {
  $deg = @{3 = '180'; 6 = '90'; 8 = '270'}[$o]
  $tool = Join-Path $PSScriptRoot 'jpegtran.exe'
  if (-not (Test-Path -LiteralPath $tool)) { throw 'jpegtran.exe 가 프로그램 폴더에 없어요' }
  & $tool -copy all -trim -rotate $deg -outfile $dst $src
  # 0 = 성공, 2 = 가벼운 경고(결과는 정상, 뒤에서 크기와 회전 표시를 검사함)
  if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 2) { throw '돌리기에 실패해서 건너뜀' }
  $size = Get-Size $dst
  Repair-Exif $dst $size[0] $size[1]
}

# 1) 폴더 받기
$Folders = @($Folders | Where-Object { $_ } | ForEach-Object { $_.Trim('"').TrimEnd('\') })
if ($Folders.Count -eq 0) {
  Write-Host '세울 사진 폴더를 이 프로그램 위로 끌어다 놓거나, 아래에 폴더 주소를 붙여넣으세요. (하위 폴더까지 모두 찾아요)'
  $p = (Read-Host '폴더 주소').Trim().Trim('"').TrimEnd('\')
  if ($p) { $Folders = @($p) }
}
if ($Folders.Count -eq 0) { Pause-End '폴더가 없어서 멈췄어요.' }

# 2) 누운 사진 찾기 (하위 폴더까지 모두)
$jobs = New-Object System.Collections.Generic.List[object]
foreach ($d in $Folders) {
  if (Test-Path -LiteralPath $d -PathType Leaf) {
    $list = @(Get-Item -LiteralPath $d)
  } elseif (Test-Path -LiteralPath $d -PathType Container) {
    Write-Host "찾는 중: $d"
    $list = @(Get-ChildItem -LiteralPath $d -File -Recurse -ErrorAction SilentlyContinue)
  } else { Write-Host "찾을 수 없어요: $d" -ForegroundColor Red; continue }
  $list = @($list | Where-Object { $_.Extension -match '^\.jpe?g$' -and $_.FullName -notlike '*\세우기전 백업\*' })
  $n = 0; $k = 0
  foreach ($f in $list) {
    $k++
    if ($k % 20 -eq 0) { Write-Progress -Activity '누운 사진 찾는 중' -Status "$k / $($list.Count)" -PercentComplete ($k * 100 / $list.Count) }
    try { $o = Get-Orientation $f.FullName } catch { continue }
    if ($o -in 3, 6, 8) { $jobs.Add([pscustomobject]@{ File = $f; O = $o }); $n++ }
  }
  Write-Progress -Activity '누운 사진 찾는 중' -Completed
  Write-Host ("{0}  →  누운 사진 {1}장 / 전체 사진 {2}장" -f $d, $n, $list.Count)
}
if ($jobs.Count -eq 0) { Pause-End '세울 사진이 없어요. (이미 다 똑바로예요)' }

Write-Host ''
Write-Host '누운 사진이 있는 폴더:'
$jobs | Group-Object { $_.File.DirectoryName } | ForEach-Object { Write-Host ("  {0,4}장  {1}" -f $_.Count, $_.Name) }
Write-Host ''
Write-Host "모두 $($jobs.Count)장을 화질 손실 없이 세웁니다." -ForegroundColor Cyan
Write-Host '원본을 따로 보관해 둘까요? 각 폴더 안에 "세우기전 백업" 폴더를 만들어 원본을 복사해 둡니다. (용량이 그만큼 더 필요해요)'
$ans = (Read-Host '백업 만들기: Y = 만들기 / 그냥 엔터 = 안 만들기').Trim()
$Backup = $ans -match '^[yYㅛ]'
if ($Backup) { Write-Host '→ 원본을 백업하면서 세웁니다.' -ForegroundColor Cyan } else { Write-Host '→ 백업 없이 바로 세웁니다.' -ForegroundColor Cyan }

# 3) 세우기 → 확인 → 바꿔치기
$done = 0; $failed = @(); $i = 0
foreach ($j in $jobs) {
  $i++; $f = $j.File
  Write-Progress -Activity '사진 세우는 중' -Status "$i / $($jobs.Count)  $($f.Name)" -PercentComplete ($i * 100 / $jobs.Count)
  $tmp = Join-Path $f.DirectoryName ($f.BaseName + '.세우는중')
  try {
    $before = Get-Size $f.FullName
    Save-Rotated $f.FullName $tmp $j.O
    $after = Get-Size $tmp
    $expect = if ($j.O -eq 3) { $before } else { @($before[1], $before[0]) }
    $cutW = $expect[0] - $after[0]; $cutH = $expect[1] - $after[1]
    if ($cutW -lt 0 -or $cutW -gt 15 -or $cutH -lt 0 -or $cutH -gt 15) { throw '돌린 결과가 이상해서 건너뜀' }
    if ((Get-Orientation $tmp) -ne 1) { throw '회전 표시가 안 바뀌어서 건너뜀' }

    $ct = $f.CreationTime; $wt = $f.LastWriteTime
    if ($Backup) {
      $bdir = Join-Path $f.DirectoryName '세우기전 백업'
      if (-not (Test-Path -LiteralPath $bdir)) { New-Item -ItemType Directory -Path $bdir | Out-Null }
      $bfile = Join-Path $bdir $f.Name
      if (-not (Test-Path -LiteralPath $bfile)) { Copy-Item -LiteralPath $f.FullName -Destination $bfile }
    }
    Move-Item -LiteralPath $tmp -Destination $f.FullName -Force
    $n = Get-Item -LiteralPath $f.FullName
    $n.CreationTime = $ct; $n.LastWriteTime = $wt                      # 날짜는 원래대로
    $done++
  } catch {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp }
    $failed += "$($f.FullName): $_"
  }
}
Write-Progress -Activity '사진 세우는 중' -Completed

# 4) 결과
Write-Host ''
Write-Host '===== 끝났어요 =====' -ForegroundColor Green
Write-Host "세운 사진: $done 장"
if ($Backup -and $done) { Write-Host '원본은 각 폴더의 "세우기전 백업" 폴더에 있어요. 확인한 뒤 지우셔도 돼요.' }
if ($failed.Count) {
  Write-Host "건너뛴 사진: $($failed.Count) 장 (원본 그대로)" -ForegroundColor Red
  $failed | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
}
Write-Host ''
Pause-End ''
