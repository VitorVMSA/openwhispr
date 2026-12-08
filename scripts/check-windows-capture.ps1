# Read-only diagnostic for this installed app's native capture-exclusion flags.
# Does not capture images, read window text, or change any window.
param([string]$ExecutablePath = "$env:LOCALAPPDATA\Programs\OpenWhispr\OpenWhispr.exe")
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class OpenWhisprCaptureDiagnostic {
    public delegate bool EnumCallback(IntPtr window, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll", SetLastError = true)] static extern bool GetWindowDisplayAffinity(IntPtr window, out uint affinity);
    public class Result {
        public long Window;
        public uint ProcessId;
        public bool Visible;
        public bool Readable;
        public uint Affinity;
        public int Error;
    }
    public static Result[] Read(uint[] processIds) {
        var wanted = new HashSet<uint>(processIds);
        var results = new List<Result>();
        EnumWindows((window, data) => {
            uint processId;
            GetWindowThreadProcessId(window, out processId);
            if (wanted.Contains(processId)) {
                uint affinity;
                bool ok = GetWindowDisplayAffinity(window, out affinity);
                results.Add(new Result { Window = window.ToInt64(), ProcessId = processId,
                    Visible = IsWindowVisible(window), Readable = ok, Affinity = affinity,
                    Error = ok ? 0 : Marshal.GetLastWin32Error() });
            }
            return true;
        }, IntPtr.Zero);
        return results.ToArray();
    }
}
'@
$appIds = @(Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -eq $ExecutablePath } | ForEach-Object { [uint32]$_.ProcessId })
if ($appIds.Count -eq 0) { throw 'The specified application is not running.' }
[OpenWhisprCaptureDiagnostic]::Read([uint32[]]$appIds) | ConvertTo-Json -Compress
