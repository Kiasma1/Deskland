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
