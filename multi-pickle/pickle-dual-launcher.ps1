#requires -version 5.1
<#
  ============================================================
   피클 2개 동시 실행 런처  (pickle-dual-launcher.ps1)
  ============================================================
   피클 공식 PC 앱 + 안드로이드 앱플레이어, 또는 앱플레이어
   멀티 인스턴스 2개를 화면 왼쪽/오른쪽에 딱 맞춰 띄웁니다.

   - 이 파일은 반드시 UTF-8 (BOM) 로 저장해야 한글이 깨지지 않습니다.
   - Windows PowerShell 5.1 (윈도우에 기본 내장) 기준입니다.
   - 처음 실행하면 설치된 앱을 찾아 config.json 을 만들고,
     다음부터는 그 설정을 그대로 씁니다.

   실행:  run-pickle-dual.bat 더블클릭
   설정:  run-pickle-dual.bat setup
   목록:  run-pickle-dual.bat list
   3분할: run-pickle-dual.bat 3   /   4분할: run-pickle-dual.bat 4
#>

param(
  [string]$Config = '',
  [switch]$Reconfigure,
  [switch]$List,
  [int]$Split = 0,
  [int]$WaitSeconds = 0
)

$ErrorActionPreference = 'Stop'

# ------------------------------------------------------------
# 0. 기본 준비
# ------------------------------------------------------------
if ($PSScriptRoot) { $script:ScriptDir = $PSScriptRoot } else { $script:ScriptDir = (Get-Location).Path }
if ([string]::IsNullOrWhiteSpace($Config)) { $Config = Join-Path $script:ScriptDir 'config.json' }

try {
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [Console]::OutputEncoding = $utf8
  $OutputEncoding = $utf8
} catch { }

function Write-Title {
  param([string]$Text)
  Write-Host ''
  Write-Host ('  ' + ('-' * 60)) -ForegroundColor DarkCyan
  Write-Host ('  ' + $Text) -ForegroundColor Cyan
  Write-Host ('  ' + ('-' * 60)) -ForegroundColor DarkCyan
}
function Write-Step { param([string]$Text) Write-Host ('  * ' + $Text) -ForegroundColor Gray }
function Write-Ok { param([string]$Text) Write-Host ('  [완료] ' + $Text) -ForegroundColor Green }
function Write-Notice { param([string]$Text) Write-Host ('  [알림] ' + $Text) -ForegroundColor Yellow }
function Write-Problem { param([string]$Text) Write-Host ('  [문제] ' + $Text) -ForegroundColor Red }
function Write-Plain { param([string]$Text) Write-Host ('  ' + $Text) -ForegroundColor Gray }

if ([System.Environment]::OSVersion.Platform -ne 'Win32NT') {
  Write-Problem '이 런처는 윈도우(Windows)에서만 동작합니다.'
  exit 1
}

# ------------------------------------------------------------
# 1. Win32 API (창 이동 / 모니터 작업 영역)
# ------------------------------------------------------------
$win32Source = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace PickleDual {

    public class WinInfo {
        public IntPtr Hwnd;
        public int Pid;
        public string Title;
        public string ClassName;
        public bool Visible;
        public bool HasCaption;
        public bool ToolWindow;
        public int X;
        public int Y;
        public int Width;
        public int Height;
    }

    public static class Native {

        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
        [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
        [DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr hWnd, out int lpdwProcessId);
        [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc lpEnumFunc, IntPtr lParam);
        [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
        [DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(POINT pt, uint dwFlags);
        [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);

        public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

        [StructLayout(LayoutKind.Sequential)]
        public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

        [StructLayout(LayoutKind.Sequential)]
        public struct POINT { public int X; public int Y; }

        [StructLayout(LayoutKind.Sequential)]
        public struct MONITORINFO {
            public int cbSize;
            public RECT rcMonitor;
            public RECT rcWork;
            public uint dwFlags;
        }

        private const int GWL_STYLE = -16;
        private const int GWL_EXSTYLE = -20;
        private const int WS_CAPTION = 0x00C00000;
        private const int WS_EX_TOOLWINDOW = 0x00000080;

        public static void MakeDpiAware() {
            try { SetProcessDPIAware(); } catch { }
        }

        public static List<WinInfo> GetTopWindows() {
            List<WinInfo> list = new List<WinInfo>();
            EnumWindows(delegate(IntPtr h, IntPtr l) {
                WinInfo wi = new WinInfo();
                wi.Hwnd = h;
                int pid = 0;
                GetWindowThreadProcessId(h, out pid);
                wi.Pid = pid;
                StringBuilder sb = new StringBuilder(512);
                GetWindowText(h, sb, sb.Capacity);
                wi.Title = sb.ToString();
                StringBuilder cb = new StringBuilder(256);
                GetClassName(h, cb, cb.Capacity);
                wi.ClassName = cb.ToString();
                wi.Visible = IsWindowVisible(h);
                RECT r;
                if (GetWindowRect(h, out r)) {
                    wi.X = r.Left;
                    wi.Y = r.Top;
                    wi.Width = r.Right - r.Left;
                    wi.Height = r.Bottom - r.Top;
                }
                int style = GetWindowLong(h, GWL_STYLE);
                wi.HasCaption = ((style & WS_CAPTION) == WS_CAPTION);
                int ex = GetWindowLong(h, GWL_EXSTYLE);
                wi.ToolWindow = ((ex & WS_EX_TOOLWINDOW) != 0);
                list.Add(wi);
                return true;
            }, IntPtr.Zero);
            return list;
        }

        public static RECT GetPrimaryWorkArea() {
            POINT pt = new POINT();
            pt.X = 0;
            pt.Y = 0;
            IntPtr mon = MonitorFromPoint(pt, 1); // MONITOR_DEFAULTTOPRIMARY
            MONITORINFO mi = new MONITORINFO();
            mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
            if (GetMonitorInfo(mon, ref mi)) { return mi.rcWork; }
            RECT fallback = new RECT();
            fallback.Left = 0; fallback.Top = 0; fallback.Right = 1280; fallback.Bottom = 720;
            return fallback;
        }

        public static bool Place(IntPtr hWnd, int x, int y, int w, int h) {
            if (IsIconic(hWnd)) { ShowWindow(hWnd, 9); }   // SW_RESTORE
            ShowWindow(hWnd, 5);                            // SW_SHOW
            bool moved = MoveWindow(hWnd, x, y, w, h, true);
            // SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED
            SetWindowPos(hWnd, IntPtr.Zero, x, y, w, h, 0x0004 | 0x0010 | 0x0020);
            return moved;
        }
    }
}
'@

try {
  Add-Type -TypeDefinition $win32Source -Language CSharp -ErrorAction Stop
} catch {
  Write-Problem '윈도우 창 제어 기능을 준비하지 못했습니다.'
  Write-Plain $_.Exception.Message
  exit 1
}
[PickleDual.Native]::MakeDpiAware() | Out-Null

# ------------------------------------------------------------
# 2. 설치된 앱 찾기
# ------------------------------------------------------------
function Get-UninstallEntries {
  $roots = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
  )
  $out = @()
  foreach ($r in $roots) {
    try {
      $items = Get-ItemProperty -Path $r -ErrorAction SilentlyContinue
      foreach ($i in $items) {
        if ($i -and $i.DisplayName) { $out += $i }
      }
    } catch { }
  }
  return $out
}

function Get-ExeFromIcon {
  param([string]$Icon)
  if ([string]::IsNullOrWhiteSpace($Icon)) { return '' }
  $s = $Icon.Trim()
  if ($s -match '^"([^"]+?\.exe)"') { return $Matches[1] }
  if ($s -match '^([^,]+?\.exe)') { return $Matches[1].Trim() }
  return ''
}

$script:ShellCom = $null
function Resolve-Shortcut {
  param([string]$Path)
  try {
    if ($null -eq $script:ShellCom) { $script:ShellCom = New-Object -ComObject WScript.Shell }
    $lnk = $script:ShellCom.CreateShortcut($Path)
    return [string]$lnk.TargetPath
  } catch { return '' }
}

function Get-ShortcutTargets {
  param([string]$NamePattern)
  $dirs = @()
  if ($env:ProgramData) { $dirs += (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs') }
  if ($env:APPDATA) { $dirs += (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs') }
  if ($env:USERPROFILE) { $dirs += (Join-Path $env:USERPROFILE 'Desktop') }
  $pub = $env:PUBLIC
  if ($pub) { $dirs += (Join-Path $pub 'Desktop') }
  $out = @()
  foreach ($d in $dirs) {
    if (-not (Test-Path -LiteralPath $d)) { continue }
    try {
      $files = Get-ChildItem -LiteralPath $d -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue
    } catch { continue }
    foreach ($f in $files) {
      if ($f.BaseName -match $NamePattern) {
        $t = Resolve-Shortcut $f.FullName
        if ($t) { $out += $t }
      }
    }
  }
  return $out
}

function Get-RunningProcessIndex {
  $map = @{}
  try {
    $procs = Get-CimInstance -ClassName Win32_Process -ErrorAction Stop
  } catch {
    return $map
  }
  foreach ($p in $procs) {
    $map[[int]$p.ProcessId] = [pscustomobject]@{
      Id          = [int]$p.ProcessId
      Parent      = [int]$p.ParentProcessId
      Name        = [string]$p.Name
      CommandLine = [string]$p.CommandLine
      Path        = [string]$p.ExecutablePath
    }
  }
  return $map
}

function Add-Found {
  param($List, [string]$Path)
  if ([string]::IsNullOrWhiteSpace($Path)) { return }
  $p = $Path.Trim()
  if ($p -notmatch '\.exe$') { return }
  if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { return }
  foreach ($x in $List) { if ($x -ieq $p) { return } }
  $List.Add($p) | Out-Null
}

function Find-LdPlayerExe {
  $found = New-Object System.Collections.Generic.List[string]
  $drive = $env:SystemDrive
  if ([string]::IsNullOrWhiteSpace($drive)) { $drive = 'C:' }

  $suffixes = @('LDPlayer14', 'LDPlayer9', 'LDPlayer64', 'LDPlayer4.0', 'LDPlayer4', 'LDPlayer')
  foreach ($s in $suffixes) {
    Add-Found $found (Join-Path $drive ("LDPlayer\$s\dnplayer.exe"))
    if ($env:ProgramFiles) { Add-Found $found (Join-Path $env:ProgramFiles ("LDPlayer\$s\dnplayer.exe")) }
    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) { Add-Found $found (Join-Path $pf86 ("LDPlayer\$s\dnplayer.exe")) }
  }

  foreach ($e in Get-UninstallEntries) {
    if ($e.DisplayName -match 'LDPlayer|LD플레이어') {
      if ($e.InstallLocation) {
        $loc = ([string]$e.InstallLocation).Trim('"').Trim()
        Add-Found $found (Join-Path $loc 'dnplayer.exe')
      }
      $exe = Get-ExeFromIcon ([string]$e.DisplayIcon)
      if ($exe) { Add-Found $found $exe }
    }
  }

  $map = Get-RunningProcessIndex
  foreach ($p in $map.Values) {
    if ($p.Name -ieq 'dnplayer.exe' -and $p.Path) { Add-Found $found $p.Path }
  }

  foreach ($t in (Get-ShortcutTargets 'LDPlayer|LD플레이어')) { Add-Found $found $t }

  if ($found.Count -gt 0) { return $found[0] }
  return ''
}

function Find-BlueStacksExe {
  $found = New-Object System.Collections.Generic.List[string]
  $drive = $env:SystemDrive
  if ([string]::IsNullOrWhiteSpace($drive)) { $drive = 'C:' }

  foreach ($dir in @('BlueStacks_nxt', 'BlueStacks')) {
    if ($env:ProgramFiles) { Add-Found $found (Join-Path $env:ProgramFiles ("$dir\HD-Player.exe")) }
    $pf86 = ${env:ProgramFiles(x86)}
    if ($pf86) { Add-Found $found (Join-Path $pf86 ("$dir\HD-Player.exe")) }
    Add-Found $found (Join-Path $drive ("Program Files\$dir\HD-Player.exe"))
  }

  foreach ($e in Get-UninstallEntries) {
    if ($e.DisplayName -match 'BlueStacks') {
      if ($e.InstallLocation) {
        $loc = ([string]$e.InstallLocation).Trim('"').Trim()
        Add-Found $found (Join-Path $loc 'HD-Player.exe')
      }
      $exe = Get-ExeFromIcon ([string]$e.DisplayIcon)
      if ($exe -and ((Split-Path $exe -Leaf) -ieq 'HD-Player.exe')) { Add-Found $found $exe }
    }
  }

  $map = Get-RunningProcessIndex
  foreach ($p in $map.Values) {
    if ($p.Name -ieq 'HD-Player.exe' -and $p.Path) { Add-Found $found $p.Path }
  }

  foreach ($t in (Get-ShortcutTargets 'BlueStacks|블루스택')) {
    if ((Split-Path $t -Leaf) -ieq 'HD-Player.exe') { Add-Found $found $t }
  }

  if ($found.Count -gt 0) { return $found[0] }
  return ''
}

function Get-BlueStacksConfPath {
  $cands = @()
  if ($env:ProgramData) { $cands += (Join-Path $env:ProgramData 'BlueStacks_nxt\bluestacks.conf') }
  if ($env:ProgramData) { $cands += (Join-Path $env:ProgramData 'BlueStacks\bluestacks.conf') }
  $cands += 'C:\ProgramData\BlueStacks_nxt\bluestacks.conf'
  $cands += 'C:\ProgramData\BlueStacks\bluestacks.conf'
  foreach ($c in $cands) { if (Test-Path -LiteralPath $c) { return $c } }
  return ''
}

function Get-BlueStacksInstances {
  $conf = Get-BlueStacksConfPath
  $names = New-Object System.Collections.Generic.List[string]
  if (-not $conf) { return $names }
  try {
    $lines = Get-Content -LiteralPath $conf -ErrorAction Stop
  } catch { return $names }
  foreach ($line in $lines) {
    if ($line -match '^\s*bst\.instance\.([A-Za-z0-9_]+)\.') {
      $id = $Matches[1]
      $exists = $false
      foreach ($n in $names) { if ($n -ieq $id) { $exists = $true } }
      if (-not $exists) { $names.Add($id) | Out-Null }
    }
  }
  return $names
}

function Find-PickleDesktop {
  $result = New-Object System.Collections.Generic.List[object]
  $excludeRe = '(?i)피클모아|picklemoa|moa|unins|uninstall|setup|update|crash|report|helper|squirrel|elevate|notification'

  # (1) 시작 메뉴에 등록된 앱 (스토어/ MSIX 형태 포함)
  try {
    $startApps = Get-StartApps -ErrorAction Stop
    foreach ($a in $startApps) {
      if ($a.Name -match '피클|Pickle' -and $a.Name -notmatch $excludeRe -and [string]$a.AppID -notmatch $excludeRe) {
        if ([string]$a.AppID -like '*!*') {
          $result.Add([pscustomobject]@{ Kind = 'appx'; AppId = [string]$a.AppID; Name = [string]$a.Name; Exe = '' }) | Out-Null
        }
      }
    }
  } catch { }

  # (2) 바로가기
  foreach ($t in (Get-ShortcutTargets '피클|Pickle')) {
    $leaf = Split-Path $t -Leaf
    if ($t -notmatch $excludeRe -and $leaf -notmatch $excludeRe) {
      $result.Add([pscustomobject]@{ Kind = 'exe'; AppId = ''; Name = $leaf; Exe = $t }) | Out-Null
    }
  }

  # (3) 자주 쓰는 설치 경로
  $roots = @()
  if ($env:LOCALAPPDATA) { $roots += @{ Path = (Join-Path $env:LOCALAPPDATA 'Programs'); Depth = 3 } }
  if ($env:LOCALAPPDATA) { $roots += @{ Path = $env:LOCALAPPDATA; Depth = 2 } }
  if ($env:APPDATA) { $roots += @{ Path = $env:APPDATA; Depth = 2 } }
  if ($env:ProgramFiles) { $roots += @{ Path = $env:ProgramFiles; Depth = 2 } }
  $pf86 = ${env:ProgramFiles(x86)}
  if ($pf86) { $roots += @{ Path = $pf86; Depth = 2 } }

  foreach ($root in $roots) {
    if (-not (Test-Path -LiteralPath $root.Path)) { continue }
    try {
      $files = Get-ChildItem -LiteralPath $root.Path -Filter '*ickle*.exe' -Recurse -Depth $root.Depth -File -ErrorAction SilentlyContinue
    } catch { continue }
    foreach ($f in $files) {
      if ($f.Name -match $excludeRe -or $f.FullName -match '(?i)피클모아|picklemoa|moa') { continue }
      $result.Add([pscustomobject]@{ Kind = 'exe'; AppId = ''; Name = $f.Name; Exe = $f.FullName }) | Out-Null
    }
  }

  # (4) 지금 실행 중인 프로세스
  $map = Get-RunningProcessIndex
  foreach ($p in $map.Values) {
    if ($p.Name -match '(?i)pickle' -and $p.Path) {
      if ($p.Path -notmatch $excludeRe -and $p.Name -notmatch $excludeRe) {
        $result.Add([pscustomobject]@{ Kind = 'exe'; AppId = ''; Name = $p.Name; Exe = $p.Path }) | Out-Null
      }
    }
  }

  if ($result.Count -gt 0) { return $result[0] }
  return $null
}

function Get-AppCatalog {
  $catalog = New-Object System.Collections.Generic.List[object]

  $pickle = Find-PickleDesktop
  if ($pickle) {
    $exeName = ''
    if ($pickle.Kind -eq 'exe') { $exeName = (Split-Path $pickle.Exe -Leaf) }
    $catalog.Add([pscustomobject]@{
        Label       = '피클 PC 앱'
        Kind        = $pickle.Kind
        Exe         = [string]$pickle.Exe
        AppId       = [string]$pickle.AppId
        Args        = @()
        Slot        = 0
        Instance    = ''
        ProcessName = $exeName
        TitleMatch  = '피클|Pickle'
      }) | Out-Null
  }

  $ld = Find-LdPlayerExe
  if ($ld) {
    $catalog.Add([pscustomobject]@{
        Label = 'LD플레이어 1번째'; Kind = 'ldplayer'; Exe = $ld; AppId = ''
        Args = @('index=0'); Slot = 0; Instance = ''; ProcessName = 'dnplayer.exe'; TitleMatch = ''
      }) | Out-Null
    $catalog.Add([pscustomobject]@{
        Label = 'LD플레이어 2번째'; Kind = 'ldplayer'; Exe = $ld; AppId = ''
        Args = @('index=1'); Slot = 1; Instance = ''; ProcessName = 'dnplayer.exe'; TitleMatch = ''
      }) | Out-Null
  }

  $bs = Find-BlueStacksExe
  if ($bs) {
    $instances = Get-BlueStacksInstances
    $i = 0
    foreach ($name in $instances) {
      $i = $i + 1
      $catalog.Add([pscustomobject]@{
          Label = ('블루스택 ' + $name); Kind = 'bluestacks'; Exe = $bs; AppId = ''
          Args = @('--instance', $name); Slot = 0; Instance = [string]$name
          ProcessName = 'HD-Player.exe'; TitleMatch = ''
        }) | Out-Null
      if ($i -ge 6) { break }
    }
    if ($instances.Count -eq 0) {
      $catalog.Add([pscustomobject]@{
          Label = '블루스택 (기본)'; Kind = 'bluestacks'; Exe = $bs; AppId = ''
          Args = @(); Slot = 0; Instance = ''
          ProcessName = 'HD-Player.exe'; TitleMatch = ''
        }) | Out-Null
    }
  }

  return $catalog
}

# ------------------------------------------------------------
# 3. config.json 읽기 / 쓰기
# ------------------------------------------------------------
function Save-Config {
  param($ConfigObject, [string]$Path)
  $json = $ConfigObject | ConvertTo-Json -Depth 8
  $enc = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($Path, $json, $enc)
  return $true
}

function New-ConfigObject {
  param($Apps, [int]$SplitCount)
  $items = @()
  $i = 0
  foreach ($a in $Apps) {
    $i = $i + 1
    $items += [ordered]@{
      order       = $i
      label       = [string]$a.Label
      kind        = [string]$a.Kind
      exe         = [string]$a.Exe
      appId       = [string]$a.AppId
      args        = @($a.Args)
      slot        = [int]$a.Slot
      instance    = [string]$a.Instance
      processName = [string]$a.ProcessName
      titleMatch  = [string]$a.TitleMatch
    }
  }
  return [ordered]@{
    version           = 1
    note              = '이 파일을 메모장으로 고쳐도 됩니다. exe 경로만 바꿔도 바로 동작합니다.'
    split             = $SplitCount
    windowWaitSeconds = 60
    apps              = $items
  }
}

function Test-AppEntry {
  param($App)
  if ([string]::IsNullOrWhiteSpace([string]$App.kind)) { return '종류(kind)가 없습니다.' }
  $kind = [string]$App.kind
  if ($kind -eq 'appx') {
    if ([string]::IsNullOrWhiteSpace([string]$App.appId)) { return 'appId 가 없습니다.' }
    if ([string]$App.appId -match '(?i)피클모아|picklemoa|moa') { return '비공식 앱(피클모아)이 저장되어 있어 다시 찾습니다.' }
    return ''
  }
  $exe = [string]$App.exe
  if ([string]::IsNullOrWhiteSpace($exe)) { return ('실행 파일 경로(exe)가 비어 있습니다. - ' + [string]$App.label) }
  if ($exe -match '(?i)피클모아|picklemoa|moa') { return ('비공식 앱(피클모아)이 저장되어 있어 다시 찾습니다: ' + $exe) }
  if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { return ('실행 파일이 없습니다: ' + $exe) }
  return ''
}

function Read-ConfigFile {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  try {
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    $obj = $raw | ConvertFrom-Json
    if (-not $obj.apps -or @($obj.apps).Count -eq 0) { return $null }
    return $obj
  } catch {
    Write-Notice ('config.json 을 읽지 못했습니다: ' + $_.Exception.Message)
    return $null
  }
}

# ------------------------------------------------------------
# 4. 기본 추천 / 직접 고르기
# ------------------------------------------------------------
function Get-RecommendedApps {
  param($Catalog)
  $pickle = $null
  $ld = @()
  $bs = @()
  foreach ($c in $Catalog) {
    if ($c.Kind -eq 'appx' -or $c.Kind -eq 'exe') { if (-not $pickle) { $pickle = $c } }
    if ($c.Kind -eq 'ldplayer') { $ld += $c }
    if ($c.Kind -eq 'bluestacks') { $bs += $c }
  }

  $picked = @()
  if ($pickle -and $ld.Count -gt 0) {
    $picked += $pickle
    $picked += $ld[0]
  } elseif ($pickle -and $bs.Count -gt 0) {
    $picked += $pickle
    $picked += $bs[0]
  } elseif ($ld.Count -ge 2) {
    $picked += $ld[0]
    $picked += $ld[1]
  } elseif ($bs.Count -ge 2) {
    $picked += $bs[0]
    $picked += $bs[1]
  } elseif ($ld.Count -eq 1 -and $bs.Count -ge 1) {
    $picked += $ld[0]
    $picked += $bs[0]
  } elseif ($ld.Count -eq 1) {
    $picked += $ld[0]
  } elseif ($bs.Count -eq 1) {
    $picked += $bs[0]
  } elseif ($pickle) {
    $picked += $pickle
  }
  return $picked
}

function Show-Catalog {
  param($Catalog, $Current)
  $i = 0
  foreach ($c in $Catalog) {
    $i = $i + 1
    $target = $c.Exe
    if ($c.Kind -eq 'appx') { $target = '시작 메뉴 앱 (' + $c.AppId + ')' }
    $mark = '   '
    if ($Current) {
      foreach ($cur in $Current) {
        if ([string]$cur.label -eq [string]$c.Label) { $mark = ' * ' }
      }
    }
    Write-Host ('  ' + $mark + $i + ') ' + $c.Label) -ForegroundColor White
    Write-Host ('        ' + $target) -ForegroundColor DarkGray
  }
}

function Read-CustomApp {
  param([int]$Order)
  Write-Host ''
  Write-Host ('  ' + $Order + '번째 앱을 직접 지정합니다.') -ForegroundColor Cyan
  Write-Plain '  1) 피클 PC 앱'
  Write-Plain '  2) LD플레이어'
  Write-Plain '  3) 블루스택'
  Write-Plain '  4) 기타 (아무 프로그램)'
  $kindNo = Read-Host '  번호'
  $path = (Read-Host '  실행 파일 전체 경로 (.exe)').Trim('"').Trim()
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
    Write-Problem ('그 경로에 파일이 없습니다: ' + $path)
    return $null
  }
  $leaf = Split-Path $path -Leaf
  $app = [pscustomobject]@{
    Label = $leaf; Kind = 'generic'; Exe = $path; AppId = ''
    Args = @(); Slot = 0; Instance = ''; ProcessName = $leaf; TitleMatch = ''
  }
  if ($kindNo -eq '2') {
    $app.Kind = 'ldplayer'; $app.ProcessName = 'dnplayer.exe'
    $idx = (Read-Host '  인스턴스 번호 (첫 번째=0, 두 번째=1) [0]').Trim()
    if ($idx -eq '') { $idx = '0' }
    $app.Slot = [int]$idx
    $app.Args = @('index=' + $idx)
    $app.Label = ('LD플레이어 ' + ([int]$idx + 1) + '번째')
  } elseif ($kindNo -eq '3') {
    $app.Kind = 'bluestacks'; $app.ProcessName = 'HD-Player.exe'
    $inst = (Read-Host '  인스턴스 이름 (예: Pie64, 비우면 기본)').Trim()
    $app.Instance = $inst
    if ($inst) { $app.Args = @('--instance', $inst); $app.Label = ('블루스택 ' + $inst) }
    else { $app.Label = '블루스택 (기본)' }
  } elseif ($kindNo -eq '1') {
    $app.Kind = 'exe'; $app.TitleMatch = '피클|Pickle'; $app.Label = '피클 PC 앱 (직접 지정)'
  }
  return $app
}

function Select-AppsInteractive {
  param($Catalog, $Recommended)
  Write-Title '실행할 앱 고르기'
  Show-Catalog $Catalog $Recommended
  Write-Host ''
  $defaults = @()
  foreach ($r in $Recommended) {
    $i = 0
    foreach ($c in $Catalog) {
      $i = $i + 1
      if ([string]$c.Label -eq [string]$r.Label) { $defaults += [string]$i }
    }
  }
  $defText = ($defaults -join ' ')
  Write-Plain ('왼쪽 칸부터 차례로 넣을 번호를 띄어쓰기로 입력하세요.')
  Write-Plain ('  예: 1 2  (3분할이면 1 2 3, 4분할이면 1 2 3 4)')
  Write-Plain ('  직접 경로를 넣으려면 d 를 입력하세요.')
  Write-Plain ('  그냥 Enter = 추천값 ' + $defText)
  $answer = (Read-Host '  번호들').Trim()

  $picked = @()
  if ($answer -eq '') {
    foreach ($d in $defaults) { $picked += $Catalog[([int]$d) - 1] }
  } elseif ($answer -imatch '^d$') {
    for ($k = 1; $k -le 2; $k++) {
      $app = Read-CustomApp $k
      if ($app) { $picked += $app }
    }
  } else {
    foreach ($tok in ($answer -split '[\s,]+')) {
      if ($tok -eq '') { continue }
      $n = 0
      if (-not [int]::TryParse($tok, [ref]$n)) { continue }
      if ($n -ge 1 -and $n -le $Catalog.Count) { $picked += $Catalog[$n - 1] }
    }
  }

  if ($picked.Count -eq 0) { return @() }
  if ($picked.Count -gt 4) { $picked = $picked[0..3] }
  return $picked
}

# ------------------------------------------------------------
# 5. 창 찾기 / 배치
# ------------------------------------------------------------
function Test-CmdSpec {
  param($App, $Proc)
  $cl = [string]$Proc.CommandLine
  $kind = [string]$App.kind
  if ($kind -eq 'ldplayer') {
    $idx = -1
    if ($cl -match 'index=(\d+)') { $idx = [int]$Matches[1] }
    if ($idx -lt 0) { $idx = 0 }   # 인자 없이 켜면 첫 번째
    if ($idx -ne [int]$App.slot) { return $false }
  }
  if ($kind -eq 'bluestacks') {
    $inst = [string]$App.instance
    if ($inst -ne '') {
      $pat = '--instance\s+"?' + [regex]::Escape($inst) + '"?(\s|$)'
      if (-not ($cl -match $pat)) { return $false }
    }
  }
  return $true
}

function Get-AppWindow {
  param($App, $ProcMap)

  $pids = New-Object System.Collections.Generic.HashSet[int]
  $procName = [string]$App.processName
  $seeds = New-Object System.Collections.Generic.HashSet[int]

  foreach ($p in $ProcMap.Values) {
    $nameHit = $false
    if ($procName -ne '' -and $p.Name -ieq $procName) { $nameHit = $true }
    if ((-not $nameHit) -and $App.pidHint -and ($p.Id -eq [int]$App.pidHint)) { $nameHit = $true }
    if ($nameHit -and (Test-CmdSpec $App $p)) { [void]$seeds.Add($p.Id) }
  }
  foreach ($s in $seeds) { [void]$pids.Add($s) }

  $changed = $true
  while ($changed) {
    $changed = $false
    foreach ($p in $ProcMap.Values) {
      if ($pids.Contains($p.Parent) -and -not $pids.Contains($p.Id)) {
        [void]$pids.Add($p.Id)
        $changed = $true
      }
    }
  }

  $titleMatch = [string]$App.titleMatch
  $best = $null
  $bestArea = 0
  foreach ($w in [PickleDual.Native]::GetTopWindows()) {
    if (-not $w.Visible) { continue }
    if (-not $w.HasCaption) { continue }
    if ($w.ToolWindow) { continue }
    if ([string]::IsNullOrWhiteSpace($w.Title)) { continue }
    if ($w.Width -lt 200 -or $w.Height -lt 150) { continue }

    $hit = $false
    if ($pids.Count -gt 0 -and $pids.Contains([int]$w.Pid)) { $hit = $true }
    if ((-not $hit) -and $pids.Count -eq 0 -and $titleMatch -ne '') {
      if ($w.Title -match $titleMatch) { $hit = $true }
    }
    if (-not $hit) { continue }

    $area = [int]$w.Width * [int]$w.Height
    if ($area -gt $bestArea) { $bestArea = $area; $best = $w }
  }
  return $best
}

function Get-LayoutSlots {
  param([int]$Count)
  $wa = [PickleDual.Native]::GetPrimaryWorkArea()
  $L = [int]$wa.Left
  $T = [int]$wa.Top
  $W = [int]($wa.Right - $wa.Left)
  $H = [int]($wa.Bottom - $wa.Top)

  $slots = @()
  if ($Count -le 1) {
    $slots += [pscustomobject]@{ X = $L; Y = $T; W = $W; H = $H }
    return $slots
  } elseif ($Count -eq 2) {
    $halfW = [int][math]::Floor($W / 2)
    $slots += [pscustomobject]@{ X = $L; Y = $T; W = $halfW; H = $H }
    $slots += [pscustomobject]@{ X = ($L + $halfW); Y = $T; W = ($W - $halfW); H = $H }
  } elseif ($Count -eq 3) {
    $third = [int][math]::Floor($W / 3)
    for ($i = 0; $i -lt 3; $i++) {
      $x = $L + ($third * $i)
      $w = $third
      if ($i -eq 2) { $w = $W - ($third * 2) }
      $slots += [pscustomobject]@{ X = $x; Y = $T; W = $w; H = $H }
    }
  } else {
    $halfW = [int][math]::Floor($W / 2)
    $halfH = [int][math]::Floor($H / 2)
    $slots += [pscustomobject]@{ X = $L; Y = $T; W = $halfW; H = $halfH }
    $slots += [pscustomobject]@{ X = ($L + $halfW); Y = $T; W = ($W - $halfW); H = $halfH }
    $slots += [pscustomobject]@{ X = $L; Y = ($T + $halfH); W = $halfW; H = ($H - $halfH) }
    $slots += [pscustomobject]@{ X = ($L + $halfW); Y = ($T + $halfH); W = ($W - $halfW); H = ($H - $halfH) }
  }
  return $slots
}

function Place-AppWindow {
  param($App, $Window, $Slot)
  $r = [PickleDual.Native]::Place($Window.Hwnd, $Slot.X, $Slot.Y, $Slot.W, $Slot.H)
  return $r
}

function Start-OneApp {
  param($App)
  $kind = [string]$App.kind
  if ($kind -eq 'appx' -and [string]$App.appId -ne '') {
    Write-Step ([string]$App.label + ' 실행 (시작 메뉴 앱)')
    Start-Process -FilePath ('shell:AppsFolder\' + [string]$App.appId) | Out-Null
    return
  }
  $exe = [string]$App.exe
  if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw ('실행 파일이 없습니다: ' + $exe)
  }
  $wd = Split-Path -Path $exe -Parent
  Write-Step ([string]$App.label + ' 실행')
  if ($App.args -and @($App.args).Count -gt 0) {
    $proc = Start-Process -FilePath $exe -ArgumentList @($App.args) -WorkingDirectory $wd -PassThru
  } else {
    $proc = Start-Process -FilePath $exe -WorkingDirectory $wd -PassThru
  }
  if ($proc) { $App | Add-Member -NotePropertyName pidHint -NotePropertyValue $proc.Id -Force }
}

# ------------------------------------------------------------
# 6. 화면에 계획 보여주기
# ------------------------------------------------------------
function Show-Plan {
  param($Apps, [int]$SplitCount, [string]$ConfigPath)
  Write-Title ('배치 계획 (' + $SplitCount + '분할)')
  $i = 0
  foreach ($a in $Apps) {
    $i = $i + 1
    $pos = '전체 화면'
    if ($SplitCount -ge 2) {
      $pos = '왼쪽'
      if ($SplitCount -eq 2) { if ($i -eq 2) { $pos = '오른쪽' } }
      elseif ($SplitCount -eq 3) { if ($i -eq 2) { $pos = '가운데' } elseif ($i -eq 3) { $pos = '오른쪽' } }
      else { if ($i -eq 2) { $pos = '오른쪽 위' } elseif ($i -eq 3) { $pos = '왼쪽 아래' } elseif ($i -eq 4) { $pos = '오른쪽 아래' } }
    }
    $target = [string]$a.exe
    if ([string]$a.kind -eq 'appx') { $target = '시작 메뉴 앱' }
    $argText = ''
    if ($a.args) { $argText = ' ' + (@($a.args) -join ' ') }
    Write-Host ('  ' + $i + ') ' + $pos + ' : ' + [string]$a.label) -ForegroundColor White
    Write-Host ('        ' + $target + $argText) -ForegroundColor DarkGray
  }
  Write-Host ''
  Write-Plain ('설정 파일: ' + $ConfigPath)
}

# ------------------------------------------------------------
# 7. 메인
# ------------------------------------------------------------
function Get-CatalogCached {
  if ($null -eq $script:AppCatalogCache) {
    Write-Step '설치된 앱을 찾는 중... (처음 한 번만, 몇 초 걸립니다)'
    $script:AppCatalogCache = Get-AppCatalog
  }
  return $script:AppCatalogCache
}

$script:AppCatalogCache = $null
$exitCode = 0
try {
  Write-Title '피클 2개 동시 실행 런처'
  Write-Plain '공식 피클 PC 앱 + 앱플레이어(또는 앱플레이어 2개)를 좌우로 나란히 띄웁니다.'

  $cfg = $null
  if (-not $Reconfigure) { $cfg = Read-ConfigFile $Config }

  # ---- 목록만 보여주고 끝내기 ----
  if ($List) {
    $catalog = @(Get-CatalogCached)
    Write-Title '찾은 앱 목록'
    if ($catalog.Count -eq 0) {
      Write-Plain '설치된 앱을 찾지 못했습니다.'
      Write-Plain 'LD플레이어나 블루스택을 설치했다면 config.json 의 exe 값을 직접 넣어 주세요.'
    } else {
      Show-Catalog $catalog $null
    }
    if ($cfg) {
      Write-Title '지금 설정 (config.json)'
      $j = 0
      foreach ($a in @($cfg.apps)) {
        $j = $j + 1
        Write-Plain ($j.ToString() + ') ' + [string]$a.label + '  ->  ' + [string]$a.exe)
      }
      Write-Plain ('파일: ' + $Config)
    } else {
      Write-Plain '아직 config.json 이 없습니다. 한 번 실행하면 자동으로 만들어집니다.'
    }
    exit 0
  }

  $apps = @()
  $splitCount = 2
  $needSave = $false

  # ---- 저장된 설정 ----
  if ($cfg) {
    $apps = @($cfg.apps | Sort-Object { [int]$_.order })
    if ($cfg.split) { $splitCount = [int]$cfg.split }
    $broken = @()
    foreach ($a in $apps) {
      $err = Test-AppEntry $a
      if ($err -ne '') { $broken += $err }
    }
    if ($broken.Count -gt 0) {
      Write-Notice '저장된 설정 중 일부를 지금 쓸 수 없습니다.'
      foreach ($b in $broken) { Write-Plain ('  - ' + $b) }
      Write-Plain '설치된 앱을 다시 찾아 설정을 고칩니다. (원래 파일은 config.json.bak 로 남깁니다)'
      try { Copy-Item -LiteralPath $Config -Destination ($Config + '.bak') -Force } catch { }
      $apps = @()
      $needSave = $true
    } else {
      Write-Ok ('저장된 설정을 그대로 씁니다. (' + $Config + ')')
    }
  }

  # ---- 설정이 없으면 자동 추천 ----
  if ($apps.Count -eq 0) {
    $catalog = @(Get-CatalogCached)

    if ($catalog.Count -eq 0) {
      Write-Notice '설치된 피클 PC 앱도, LD플레이어도, 블루스택도 찾지 못했습니다.'
      Write-Plain '앱플레이어를 이미 설치하셨다면 지금 경로를 직접 넣으실 수 있습니다.'
      Write-Plain '  예) C:\LDPlayer\LDPlayer9\dnplayer.exe'
      $manual = Read-CustomApp 1
      if ($manual) { $catalog = @($manual) }
      if ($catalog.Count -eq 0) {
        Write-Problem '실행할 앱이 없습니다.'
        Write-Plain '1) LD플레이어나 블루스택을 설치하고 멀티 인스턴스를 2개 만들어 주세요.'
        Write-Plain '2) 그다음 이 런처를 다시 실행하면 자동으로 찾습니다.'
        Write-Plain '   (LD플레이어: LDMultiPlayer -> 새 인스턴스 추가)'
        Write-Plain '   (블루스택: 멀티 인스턴스 관리자 -> 인스턴스 만들기)'
        exit 1
      }
    }

    $recommended = @(Get-RecommendedApps $catalog)
    if ($recommended.Count -eq 0) { $recommended = @($catalog[0]) }

    if ($Reconfigure) {
      $picked = @(Select-AppsInteractive $catalog $recommended)
      if ($picked.Count -gt 0) { $recommended = $picked }
    }
    $apps = $recommended
    $splitCount = $apps.Count
    $needSave = $true
  }

  # ---- 분할 수 정리 ----
  if ($Split -gt 0) { $splitCount = $Split }
  if ($splitCount -lt 1) { $splitCount = 1 }
  if ($splitCount -gt $apps.Count) { $splitCount = $apps.Count }
  if ($apps.Count -gt $splitCount) {
    Write-Notice (('{0}분할이라 앞의 {0}개만 배치합니다. (설정된 앱 {1}개)' -f $splitCount, $apps.Count))
    $apps = @($apps[0..($splitCount - 1)])
  }

  if ($apps.Count -eq 1) {
    Write-Notice '앱이 1개만 잡혔습니다. 이 창은 화면 전체 크기로 놓습니다.'
    Write-Plain '2개를 나란히 띄우려면 앱플레이어 멀티 인스턴스를 2개 만들어 주세요.'
    Write-Plain '  LD플레이어: LDMultiPlayer 실행 -> 새 인스턴스 추가'
    Write-Plain '  블루스택: 멀티 인스턴스 관리자 -> 인스턴스 만들기'
  }

  if ($needSave) {
    try {
      $obj = New-ConfigObject $apps $splitCount
      [void](Save-Config $obj $Config)
      Write-Ok ('설정을 저장했습니다: ' + $Config)
      Write-Plain '경로가 바뀌면 이 파일의 exe 값만 고치면 됩니다. (다시 고르려면 run-pickle-dual.bat setup)'
    } catch {
      Write-Notice ('config.json 을 저장하지 못했습니다: ' + $_.Exception.Message)
      Write-Plain '이 폴더에 쓰기 권한이 없을 수 있습니다. 폴더를 바탕화면 등으로 옮겨 보세요.'
    }
  }

  Show-Plan $apps $splitCount $Config

  # ---- 이미 떠 있는 창 확인 (중복 실행 방지) ----
  Write-Title '창 준비'
  $procMap = Get-RunningProcessIndex
  $windows = New-Object 'object[]' $apps.Count
  $existingCount = 0
  for ($i = 0; $i -lt $apps.Count; $i++) {
    $w = Get-AppWindow $apps[$i] $procMap
    if ($w) {
      $windows[$i] = $w
      $existingCount = $existingCount + 1
      Write-Ok ([string]$apps[$i].label + ' 는 이미 떠 있어서 새로 켜지 않습니다.')
    }
  }

  # ---- 없는 것만 실행 ----
  for ($i = 0; $i -lt $apps.Count; $i++) {
    if ($windows[$i]) { continue }
    try {
      Start-OneApp $apps[$i]
    } catch {
      Write-Problem ([string]$apps[$i].label + ' 실행 실패: ' + $_.Exception.Message)
    }
  }

  # ---- 창이 뜰 때까지 기다리며 자리 잡기 ----
  $slots = @(Get-LayoutSlots $splitCount)
  $waitSec = 60
  if ($cfg -and $cfg.windowWaitSeconds) { $waitSec = [int]$cfg.windowWaitSeconds }
  if ($WaitSeconds -gt 0) { $waitSec = $WaitSeconds }
  $deadline = (Get-Date).AddSeconds($waitSec)
  $arranged = @{}
  $tick = 0

  while ($true) {
    $tick = $tick + 1
    if ($tick % 2 -eq 1) { $procMap = Get-RunningProcessIndex }
    $allDone = $true
    for ($i = 0; $i -lt $apps.Count; $i++) {
      if ($arranged.ContainsKey($i)) { continue }
      $w = Get-AppWindow $apps[$i] $procMap
      if ($w) {
        [void](Place-AppWindow $apps[$i] $w $slots[$i])
        $arranged[$i] = $w
        Write-Ok ([string]$apps[$i].label + ' 창을 ' + ($i + 1) + '번 자리에 맞췄습니다.')
      } else {
        $allDone = $false
      }
    }
    if ($allDone) { break }
    if ((Get-Date) -ge $deadline) { break }
    Start-Sleep -Milliseconds 800
  }

  # ---- 앱이 스스로 크기를 바꾸는 경우 대비, 한 번 더 정렬 ----
  if ($arranged.Count -gt 0) {
    Start-Sleep -Milliseconds 500
    $procMap = Get-RunningProcessIndex
    for ($i = 0; $i -lt $apps.Count; $i++) {
      if (-not $arranged.ContainsKey($i)) {
        $w = Get-AppWindow $apps[$i] $procMap
        if ($w) { $arranged[$i] = $w }
      }
      if ($arranged.ContainsKey($i)) {
        [void](Place-AppWindow $apps[$i] $arranged[$i] $slots[$i])
      }
    }
    if ($arranged.ContainsKey(0)) {
      [void][PickleDual.Native]::SetForegroundWindow($arranged[0].Hwnd)
    }
  }

  $placedCount = $arranged.Count

  Write-Title '결과'
  if ($placedCount -eq $apps.Count -and $placedCount -gt 0) {
    Write-Ok ('창 ' + $placedCount + '개를 나란히 배치했습니다.')
    if ($existingCount -eq $apps.Count) {
      Write-Plain '이미 떠 있던 창이라 새로 켜지 않고 위치만 다시 정리했습니다.'
    }
  } elseif ($placedCount -gt 0) {
    Write-Notice ('창 ' + $placedCount + '개만 찾았습니다. (계획 ' + $apps.Count + '개)')
    Write-Plain '앱이 아직 로딩 중이면 조금 뒤에 이 런처를 한 번 더 실행해 주세요.'
    Write-Plain '이미 떠 있는 창은 다시 켜지 않고 위치만 맞춥니다.'
    $exitCode = 1
  } else {
    Write-Problem '창을 찾지 못했습니다.'
    Write-Plain '1) 앱이 실제로 켜졌는지 작업 표시줄을 확인해 주세요.'
    Write-Plain '2) 앱플레이어가 다른 이름으로 떠 있으면 config.json 의 processName 을 고쳐 주세요.'
    Write-Plain ('   지금 설정 파일: ' + $Config)
    Write-Plain '3) 앱을 관리자 권한으로 켰다면 이 런처도 관리자 권한으로 실행해 주세요.'
    $exitCode = 1
  }

  Write-Plain ''
  Write-Plain '다음부터는 run-pickle-dual.bat 만 더블클릭하면 됩니다.'
  Write-Plain '앱을 다시 고르려면: run-pickle-dual.bat setup / 목록 보기: run-pickle-dual.bat list'
} catch {
  Write-Problem ('예상치 못한 오류: ' + $_.Exception.Message)
  if ($_.ScriptStackTrace) { Write-Plain ($_.ScriptStackTrace) }
  $exitCode = 1
}

if ($exitCode -eq 0) { Start-Sleep -Milliseconds 1400 }
exit $exitCode
