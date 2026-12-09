# 单元测试：验证 DesktopOrganizerSupport 对酷呆桌面（Coodesker）与常见桌面整理/小组件的识别与防误判逻辑
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$hostDir = Join-Path $repoRoot 'host'
$libDir = Join-Path $hostDir 'lib'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw '找不到 csc.exe' }

$tempDir = Join-Path ([IO.Path]::GetTempPath()) ('deskland-organizer-test-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $tempDir | Out-Null
try {
    $testCs = Join-Path $tempDir 'OrganizerTests.cs'
    $testExe = Join-Path $tempDir 'OrganizerTests.exe'
    @'
using System;
using System.Collections.Generic;
using System.Drawing;

static class OrganizerTests
{
    static int passed, failed;

    static void Assert(bool cond, string name)
    {
        if (cond) { passed++; }
        else { failed++; Console.Error.WriteLine("FAIL: " + name); }
    }

    static Native.RECT R(int l, int t, int r, int b)
    {
        return new Native.RECT { Left = l, Top = t, Right = r, Bottom = b };
    }

    static int Main()
    {
        var mon = new Rectangle(0, 0, 2560, 1440);
        const int WS_POPUP = unchecked((int)0x80000000);
        const int WS_CHILD = 0x40000000;
        const int WS_CAPTION = 0x00C00000;
        const int WS_EX_TRANSPARENT = 0x00000020;

        // 1. 酷呆桌面注入 explorer.exe 创建的收纳盒子 (_name_box_) 与智能盒子 (_name_smart_) 必须命中
        Assert(DesktopOrganizerSupport.IsCoodeskerBoxWindow("SysListView32", "_name_box_"), "Coodesker _name_box_ match");
        Assert(DesktopOrganizerSupport.IsCoodeskerBoxWindow("SysListView32", "_name_smart_"), "Coodesker _name_smart_ match");
        Assert(!DesktopOrganizerSupport.IsCoodeskerBoxWindow("SysListView32", "FolderView"), "Native FolderView is not Coodesker box");
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(true, false, true, "explorer", "SysListView32", "_name_box_", WS_CHILD, 0, false), "Inspect Coodesker box under explorer");
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, true, "explorer", "SysListView32", "_name_smart_", WS_POPUP, 0, false), "Inspect top-level Coodesker smart box");

        // 2. 酷呆桌面画布 (_cls_desk_)、小组件 (_cls_widget_)、Duilib 窗口 (_win_xwnd_) 在 explorer.exe 下必须命中
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, true, "explorer", "_cls_desk_", "_name_desk_", WS_POPUP, 0, false), "Inspect Coodesker _cls_desk_");
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, true, "explorer", "_cls_widget_", "", WS_POPUP, 0, false), "Inspect Coodesker _cls_widget_");
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, true, "explorer", "_win_xwnd_", "", WS_POPUP, 0, false), "Inspect Coodesker _win_xwnd_");
        Assert(DesktopOrganizerSupport.IsFullScreenCanvasClass("_cls_desk_"), "_cls_desk_ recognized as canvas");

        // 3. 原生 Explorer 窗口、普通软件、竞争壁纸软件必须被过滤
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(true, false, true, "explorer", "SysListView32", "FolderView", WS_CHILD, 0, false), "Skip native FolderView");
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, true, "explorer", "CabinetWClass", "File Explorer", WS_CAPTION, 0, false), "Skip Explorer window");
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, false, "chrome", "Chrome_WidgetWin_1", "Chrome", WS_CAPTION, 0, false), "Skip Chrome");
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, false, "wallpaper64", "WPEDesktopDX11Window", "", WS_POPUP, 0, false), "Skip Wallpaper Engine");
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, true, false, "deskland", "_cls_widget_", "", WS_POPUP, 0, false), "Skip own process");
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, false, "coodesker-x64", "_cls_widget_", "", WS_POPUP, 0, true), "Skip zoomed window");
        Assert(!DesktopOrganizerSupport.ShouldInspectOrganizerWindow(true, false, false, "unknown", "CustomOverlay", "", WS_CHILD, WS_EX_TRANSPARENT, false), "Skip unknown transparent overlay");

        // 4. 其他已知桌面整理/小组件（Fences、360、腾讯、Rainmeter）正常放行
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, false, "rainmeter", "MeterWindow", "", WS_POPUP, 0, false), "Inspect Rainmeter MeterWindow");
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, false, "fences", "FencesDesktopWindow", "", WS_POPUP, 0, false), "Inspect Fences");
        Assert(DesktopOrganizerSupport.ShouldInspectOrganizerWindow(false, false, false, "360desktoplite64", "360DirectUICls", "", WS_POPUP, 0, false), "Inspect 360DirectUICls");

        // 5. 盒子尺寸边界检查
        Assert(DesktopOrganizerSupport.IsBoxSizedForMonitor(R(40, 40, 440, 340), mon), "Normal 400x300 box accepted");
        Assert(!DesktopOrganizerSupport.IsBoxSizedForMonitor(R(0, 0, 2560, 1440), mon), "Full-screen canvas rejected as single box");
        Assert(!DesktopOrganizerSupport.IsBoxSizedForMonitor(R(10, 10, 40, 35), mon), "Tiny 30x25 control rejected");
        Assert(!DesktopOrganizerSupport.IsBoxSizedForMonitor(R(2550, 40, 2950, 340), mon), "Mostly off-screen box rejected");

        // 6. 去重与合并逻辑（外框覆盖内列表只留 1 个；盒子内部图标不重复叠加，盒外游离图标保留）
        var dedup = DesktopOrganizerSupport.DeduplicateBoxes(new List<Native.RECT>
        {
            R(100, 100, 500, 400),
            R(108, 128, 492, 392),
            R(700, 100, 1100, 400)
        });
        Assert(dedup.Count == 2, "Deduplicate inner box inside outer frame -> 2");

        var merged = DesktopOrganizerSupport.MergeIconsAndBoxes(
            new List<Native.RECT> { R(120, 150, 200, 240), R(1800, 100, 1880, 190) },
            dedup,
            mon);
        Assert(merged.Count == 3, "Merge keeps 2 boxes + 1 loose icon outside boxes -> 3");

        // 7. FolderView 视觉占位提取测试（单图标+文字桥接、顶部 24px 折叠栏、L 型图标群分块、满屏/噪点过滤）
        int cols = 320, rows = 180, cell = 8; // 2560x1440
        var grid = new bool[rows, cols];
        Action<int, int, int, int> fill = (x0, y0, x1, y1) =>
        {
            for (int y = y0; y <= y1; y++)
                for (int x = x0; x <= x1; x++)
                    grid[y, x] = true;
        };
        // 顶部 3 个酷呆折叠栏（高度 3*8=24px）
        fill(50, 1, 130, 3);
        fill(140, 1, 220, 3);
        fill(230, 1, 305, 3);
        // 单个散落图标（图形 + 1 格空隙 + 下方文字，应桥接成 1 个矩形）
        fill(150, 80, 156, 86);
        fill(150, 88, 156, 90);
        // 1x1 噪点（应过滤）
        fill(0, 0, 1, 1);

        var visRects = DesktopOrganizerSupport.ExtractRectsFromOccupancyGrid(grid, cols, rows, cell, 0, 0, mon);
        Assert(visRects.Count == 4, "Visual grid extracts 3 top bars + 1 bridged icon (noise filtered), got " + visRects.Count);

        // L 型大图标群应拆分成多个子块，不能覆盖右上角空白区
        var lGrid = new bool[rows, cols];
        for (int y = 20; y <= 80; y++) for (int x = 10; x <= 18; x++) lGrid[y, x] = true;
        for (int y = 72; y <= 80; y++) for (int x = 10; x <= 70; x++) lGrid[y, x] = true;
        var lRects = DesktopOrganizerSupport.ExtractRectsFromOccupancyGrid(lGrid, cols, rows, cell, 0, 0, mon);
        Assert(lRects.Count >= 4, "L-shaped cluster subdivided into tiles, got " + lRects.Count);
        bool coversEmptyCorner = false;
        for (int i = 0; i < lRects.Count; i++)
        {
            var r = lRects[i];
            // 空角中心 (45*8=360, 35*8=280) 不应落入任何矩形
            if (r.Left <= 360 && r.Right >= 360 && r.Top <= 280 && r.Bottom >= 280) coversEmptyCorner = true;
        }
        Assert(!coversEmptyCorner, "L-shaped subdivision leaves empty inner corner uncovered");

        // 满屏不透明帧应被拒绝（防把整屏当成一个巨型云朵）
        var fullGrid = new bool[rows, cols];
        for (int y = 0; y < rows; y++) for (int x = 0; x < cols; x++) fullGrid[y, x] = true;
        var fullRects = DesktopOrganizerSupport.ExtractRectsFromOccupancyGrid(fullGrid, cols, rows, cell, 0, 0, mon);
        Assert(fullRects.Count == 0, "Full-screen opaque frame rejected");

        Console.WriteLine(string.Format("OrganizerTests: {0} passed, {1} failed", passed, failed));
        return failed == 0 ? 0 : 1;
    }
}
'@ | Set-Content -LiteralPath $testCs -Encoding UTF8

    & $csc /nologo /target:exe /platform:x64 /codepage:65001 /main:OrganizerTests `
        /out:"$testExe" `
        /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:System.Web.Extensions.dll `
        /r:"$libDir\Microsoft.Web.WebView2.Core.dll" /r:"$libDir\Microsoft.Web.WebView2.WinForms.dll" `
        "$hostDir\DesktopHost.cs" "$hostDir\Themes.cs" "$testCs"
    if ($LASTEXITCODE -ne 0) { throw '测试编译失败' }
    & $testExe
    if ($LASTEXITCODE -ne 0) { throw '单元测试失败' }
} finally {
    if (Test-Path -LiteralPath $tempDir) { Remove-Item -LiteralPath $tempDir -Recurse -Force }
}
