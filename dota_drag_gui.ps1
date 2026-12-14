# Dota 装备栏拖动宏 - 图形界面版
# 热键（游戏里也能用）：F6 记录格子A，F7 记录格子B，F8 开始/暂停
param([switch]$SelfTest)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class DotaMacroNative {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
    public static void LeftDown() { mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero); }
    public static void LeftUp()   { mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero); }
}
"@
[DotaMacroNative]::SetProcessDPIAware() | Out-Null
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------- 共享状态（界面线程和拖动线程共用） ----------
$sync = [hashtable]::Synchronized(@{
    Running = $false; Quit = $false; Done = $false; Error = $null; Count = 0
    A = $null; B = $null
    Hold = 60; Steps = 8; StepDelay = 10; HoldUp = 50; Pause = 150; Limit = 0
    TopMost = $true
})
$paramKeys = 'Hold', 'Steps', 'StepDelay', 'HoldUp', 'Pause', 'Limit'

# ---------- 读取上次的设置 ----------
$cfgPath = Join-Path $PSScriptRoot 'settings.json'
if (Test-Path $cfgPath) {
    try {
        $c = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in $paramKeys) { if ($null -ne $c.$k) { $sync[$k] = [int]$c.$k } }
        foreach ($k in 'A', 'B') { if ($c.$k -and $c.$k.Count -eq 2) { $sync[$k] = [int[]]$c.$k } }
        if ($null -ne $c.TopMost) { $sync.TopMost = [bool]$c.TopMost }
    } catch { }
}

# ---------- 拖动线程 ----------
$worker = {
    param($sync)
    function Drag($from, $to) {
        [DotaMacroNative]::SetCursorPos($from[0], $from[1]) | Out-Null
        Start-Sleep -Milliseconds 20
        [DotaMacroNative]::LeftDown()
        try {
            Start-Sleep -Milliseconds $sync.Hold
            $n = [Math]::Max(1, $sync.Steps)
            for ($i = 1; $i -le $n; $i++) {
                $x = [int]($from[0] + ($to[0] - $from[0]) * $i / $n)
                $y = [int]($from[1] + ($to[1] - $from[1]) * $i / $n)
                [DotaMacroNative]::SetCursorPos($x, $y) | Out-Null
                Start-Sleep -Milliseconds $sync.StepDelay
            }
            Start-Sleep -Milliseconds $sync.HoldUp
        } finally {
            [DotaMacroNative]::LeftUp()
        }
    }
    while (-not $sync.Quit) {
        if ($sync.Running -and $sync.A -and $sync.B) {
            try {
                Drag $sync.A $sync.B
                Start-Sleep -Milliseconds $sync.Pause
                if (-not $sync.Running -or $sync.Quit) { continue }
                Drag $sync.B $sync.A
                Start-Sleep -Milliseconds $sync.Pause
                $sync.Count++
                if ($sync.Limit -gt 0 -and $sync.Count -ge $sync.Limit) {
                    $sync.Running = $false; $sync.Done = $true
                }
            } catch {
                $sync.Error = $_.ToString(); $sync.Running = $false
            }
        } else {
            Start-Sleep -Milliseconds 20
        }
    }
}
$rs = [runspacefactory]::CreateRunspace(); $rs.Open()
$ps = [powershell]::Create(); $ps.Runspace = $rs
[void]$ps.AddScript($worker).AddArgument($sync)
$handle = $ps.BeginInvoke()

# ---------- 界面 ----------
$font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Dota 拖动宏'
$form.Font = $font
$form.AutoScaleMode = 'Dpi'
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.ClientSize = New-Object System.Drawing.Size(364, 470)
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.TopMost = $sync.TopMost

function Add-Ctl($parent, $ctl, $x, $y, $w, $h) {
    $ctl.Location = New-Object System.Drawing.Point($x, $y)
    $ctl.Size = New-Object System.Drawing.Size($w, $h)
    $parent.Controls.Add($ctl); $ctl
}

# 格子位置
$grpPos = Add-Ctl $form (New-Object System.Windows.Forms.GroupBox) 12 8 340 100
$grpPos.Text = '格子位置（鼠标悬停在格子上按热键记录）'
$lblA = Add-Ctl $grpPos (New-Object System.Windows.Forms.Label) 14 28 220 22
$lblB = Add-Ctl $grpPos (New-Object System.Windows.Forms.Label) 14 62 220 22
$hintA = Add-Ctl $grpPos (New-Object System.Windows.Forms.Label) 250 28 80 22
$hintB = Add-Ctl $grpPos (New-Object System.Windows.Forms.Label) 250 62 80 22
$hintA.Text = '按 F6'; $hintB.Text = '按 F7'
$hintA.ForeColor = [System.Drawing.Color]::Gray
$hintB.ForeColor = [System.Drawing.Color]::Gray

# 参数
$grpParam = Add-Ctl $form (New-Object System.Windows.Forms.GroupBox) 12 116 340 222
$grpParam.Text = '参数'
$rows = @(
    @('Hold',      '按下后停顿（毫秒）',     0, 2000),
    @('Steps',     '拖动分几步移动',         1, 100),
    @('StepDelay', '每步间隔（毫秒）',       0, 500),
    @('HoldUp',    '松开前停顿（毫秒）',     0, 2000),
    @('Pause',     '两次拖动间隔（毫秒）',   0, 5000),
    @('Limit',     '来回次数（0 = 无限）',   0, 100000)
)
$y = 26
foreach ($r in $rows) {
    $lbl = Add-Ctl $grpParam (New-Object System.Windows.Forms.Label) 14 ($y + 3) 190 22
    $lbl.Text = $r[1]
    $num = Add-Ctl $grpParam (New-Object System.Windows.Forms.NumericUpDown) 220 $y 100 24
    $num.Minimum = $r[2]; $num.Maximum = $r[3]
    $num.Value = [Math]::Min([Math]::Max($sync[$r[0]], $r[2]), $r[3])
    $num.Tag = $r[0]
    $num.Add_ValueChanged({ $sync[$this.Tag] = [int]$this.Value })
    $y += 32
}

# 按钮
$btnStart = Add-Ctl $form (New-Object System.Windows.Forms.Button) 12 350 200 42
$btnStart.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 11, [System.Drawing.FontStyle]::Bold)
$chkTop = Add-Ctl $form (New-Object System.Windows.Forms.CheckBox) 230 360 120 24
$chkTop.Text = '窗口置顶'
$chkTop.Checked = $sync.TopMost
$chkTop.Add_CheckedChanged({ $form.TopMost = $this.Checked; $sync.TopMost = $this.Checked })

# 状态
$lblStatus = Add-Ctl $form (New-Object System.Windows.Forms.Label) 12 404 220 22
$lblCount = Add-Ctl $form (New-Object System.Windows.Forms.Label) 236 404 120 22
$lblCount.TextAlign = 'MiddleRight'
$lblKeys = Add-Ctl $form (New-Object System.Windows.Forms.Label) 12 436 340 22
$lblKeys.Text = 'F6 记录 A　·　F7 记录 B　·　F8 开始 / 暂停'
$lblKeys.ForeColor = [System.Drawing.Color]::Gray

$script:msg = '准备就绪'
function Set-Text($ctl, $text) { if ($ctl.Text -ne $text) { $ctl.Text = $text } }
function Format-Pos($p) { if ($p) { "($($p[0]), $($p[1]))" } else { '未设置' } }

function Update-UI {
    Set-Text $lblA ("A 上方格子：" + (Format-Pos $sync.A))
    Set-Text $lblB ("B 下方格子：" + (Format-Pos $sync.B))
    if ($sync.Error) { $script:msg = '出错：' + $sync.Error; $sync.Error = $null }
    if ($sync.Done) { $script:msg = '已完成设定次数'; $sync.Done = $false }
    if ($sync.Running) {
        Set-Text $btnStart '■ 停止 (F8)'
        $btnStart.BackColor = [System.Drawing.Color]::FromArgb(255, 220, 220)
        Set-Text $lblStatus '状态：运行中…'
    } else {
        Set-Text $btnStart '▶ 开始 (F8)'
        $btnStart.BackColor = [System.Drawing.Color]::FromArgb(220, 245, 220)
        Set-Text $lblStatus ('状态：' + $script:msg)
    }
    Set-Text $lblCount ("已完成 $($sync.Count) 次")
}

function Switch-Run {
    if ($sync.Running) {
        $sync.Running = $false; $script:msg = '已暂停'
    } elseif (-not $sync.A -or -not $sync.B) {
        $script:msg = '请先用 F6 / F7 记录两个格子'
    } else {
        $sync.Count = 0; $sync.Done = $false; $sync.Running = $true
    }
    Update-UI
}

function Get-Pos {
    $p = New-Object 'DotaMacroNative+POINT'
    [DotaMacroNative]::GetCursorPos([ref]$p) | Out-Null
    [int[]]@($p.X, $p.Y)
}

$btnStart.Add_Click({ Switch-Run })

# 全局热键：轮询按键状态，只在按下的那一下触发
$prev = @{}
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 30
$timer.Add_Tick({
    foreach ($vk in 0x75, 0x76, 0x77) {
        $down = ([DotaMacroNative]::GetAsyncKeyState($vk) -band 0x8000) -ne 0
        if ($down -and -not $prev[$vk]) {
            switch ($vk) {
                0x75 { $sync.A = Get-Pos; $script:msg = '已记录格子 A' }
                0x76 { $sync.B = Get-Pos; $script:msg = '已记录格子 B' }
                0x77 { Switch-Run }
            }
        }
        $prev[$vk] = $down
    }
    Update-UI
})

$form.Add_Shown({
    Update-UI
    $timer.Start()
    if ($SelfTest) {
        $t = New-Object System.Windows.Forms.Timer
        $t.Interval = 1500
        $t.Add_Tick({ $this.Stop(); $form.Close() })
        $t.Start()
    }
})

$form.Add_FormClosing({
    $timer.Stop()
    $sync.Running = $false; $sync.Quit = $true
    [void]$handle.AsyncWaitHandle.WaitOne(3000)
    [DotaMacroNative]::LeftUp()
    if (-not $SelfTest) {
        try {
            $out = [ordered]@{ A = $sync.A; B = $sync.B; TopMost = $sync.TopMost }
            foreach ($k in $paramKeys) { $out[$k] = $sync[$k] }
            $out | ConvertTo-Json | Set-Content $cfgPath -Encoding UTF8
        } catch { }
    }
})

try {
    [System.Windows.Forms.Application]::Run($form)
} catch {
    [System.Windows.Forms.MessageBox]::Show($_.ToString(), 'Dota 拖动宏 出错') | Out-Null
} finally {
    $ps.Dispose(); $rs.Close()
}
if ($SelfTest) { 'SELFTEST OK' }
