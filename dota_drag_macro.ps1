# Dota 装备栏来回拖动宏
# F6 = 记录格子A（上面）  F7 = 记录格子B（下面）
# F8 = 开始 / 暂停          F10 = 退出

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class M {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
    public const uint LEFTDOWN = 0x0002, LEFTUP = 0x0004;
}
"@
[M]::SetProcessDPIAware() | Out-Null

# ===== 可调参数（毫秒）=====
$HoldBeforeMove = 60    # 按下后停顿，让游戏识别为拖动
$MoveSteps      = 8     # 拖动过程分几步移动
$StepDelay      = 10    # 每步间隔
$HoldBeforeUp   = 50    # 到达目标后停顿再松开
$PauseBetween   = 150   # 两次拖动之间的间隔
# ==========================

$VK_F6 = 0x75; $VK_F7 = 0x76; $VK_F8 = 0x77; $VK_F10 = 0x79
$A = $null; $B = $null; $running = $false

function Pressed($vk) { ([M]::GetAsyncKeyState($vk) -band 0x0001) -ne 0 }
function Cursor { $p = New-Object M+POINT; [M]::GetCursorPos([ref]$p) | Out-Null; $p }

function Drag($from, $to) {
    [M]::SetCursorPos($from.X, $from.Y) | Out-Null
    Start-Sleep -Milliseconds 20
    [M]::mouse_event([M]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds $HoldBeforeMove
    for ($i = 1; $i -le $MoveSteps; $i++) {
        $x = [int]($from.X + ($to.X - $from.X) * $i / $MoveSteps)
        $y = [int]($from.Y + ($to.Y - $from.Y) * $i / $MoveSteps)
        [M]::SetCursorPos($x, $y) | Out-Null
        Start-Sleep -Milliseconds $StepDelay
    }
    Start-Sleep -Milliseconds $HoldBeforeUp
    [M]::mouse_event([M]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
}

# 清掉启动前残留的按键状态
foreach ($k in $VK_F6, $VK_F7, $VK_F8, $VK_F10) { [void](Pressed $k) }

Write-Host "鼠标移到【上面的装备】按 F6，移到【下面的格子】按 F7"
Write-Host "F8 开始/暂停，F10 退出"

while ($true) {
    if (Pressed $VK_F10) {
        [M]::mouse_event([M]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
        Write-Host "已退出"; break
    }
    if (Pressed $VK_F6) { $A = Cursor; Write-Host "格子A = ($($A.X), $($A.Y))" }
    if (Pressed $VK_F7) { $B = Cursor; Write-Host "格子B = ($($B.X), $($B.Y))" }
    if (Pressed $VK_F8) {
        if (-not $A -or -not $B) { Write-Host "请先用 F6 / F7 记录两个格子" }
        else { $running = -not $running; Write-Host ($(if ($running) { "开始" } else { "暂停" })) }
    }
    if ($running) {
        Drag $A $B; Start-Sleep -Milliseconds $PauseBetween
        if (Pressed $VK_F8) { $running = $false; Write-Host "暂停"; continue }
        if (Pressed $VK_F10) { [M]::mouse_event([M]::LEFTUP,0,0,0,[UIntPtr]::Zero); Write-Host "已退出"; break }
        Drag $B $A; Start-Sleep -Milliseconds $PauseBetween
    } else {
        Start-Sleep -Milliseconds 20
    }
}
