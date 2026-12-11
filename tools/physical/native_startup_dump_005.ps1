param([int]$RootProcessId, [string]$OutputDirectory, [string]$SymbolPath = '')
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class EntropyNativeDump {
  [DllImport("dbghelp.dll", SetLastError=true)]
  public static extern bool MiniDumpWriteDump(IntPtr process, uint processId,
      IntPtr file, uint dumpType, IntPtr exception, IntPtr stream, IntPtr callback);
}
'@
$all = @(Get-CimInstance Win32_Process)
$ids = @($RootProcessId)
for ($depth=0; $depth -lt 4; $depth++) {
  $children = @($all | Where-Object { $ids -contains [int]$_.ParentProcessId } | ForEach-Object { [int]$_.ProcessId })
  $ids = @($ids + $children | Select-Object -Unique)
}
$records = @()
foreach ($processId in $ids) {
  try {
    $p = Get-Process -Id $processId
    $dump = Join-Path $OutputDirectory ("process-" + $processId + ".dmp")
    $stream = [System.IO.File]::Open($dump, [System.IO.FileMode]::Create)
    try {
      # Normal thread stacks plus handles, unloaded modules, full memory map and
      # thread metadata. No full-process-memory request is needed for this stall.
      $ok = [EntropyNativeDump]::MiniDumpWriteDump($p.Handle, [uint32]$processId,
          $stream.SafeFileHandle.DangerousGetHandle(), [uint32]0x1824,
          [IntPtr]::Zero, [IntPtr]::Zero, [IntPtr]::Zero)
      $nativeError = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    } finally { $stream.Dispose() }
    $threads = @($p.Threads | ForEach-Object {
      $wait = $null
      if ($_.ThreadState -eq 'Wait') { $wait = [string]$_.WaitReason }
      @{id=$_.Id; state=[string]$_.ThreadState; wait_reason=$wait; cpu_ms=$_.TotalProcessorTime.TotalMilliseconds; start_address=$_.StartAddress.ToInt64()}
    })
    $modules = @($p.Modules | ForEach-Object {
      @{name=$_.ModuleName; path=$_.FileName; base=$_.BaseAddress.ToInt64(); bytes=$_.ModuleMemorySize}
    })
    $records += @{id=$processId; name=$p.ProcessName; cpu_ms=$p.TotalProcessorTime.TotalMilliseconds;
      dump=$dump; dump_succeeded=$ok; win32_error=$nativeError; threads=$threads; modules=$modules}
    $debugger = Get-Command cdb.exe -ErrorAction SilentlyContinue
    if (-not $debugger) {
      $candidate = 'C:\Program Files (x86)\Windows Kits\10\Debuggers\x64\cdb.exe'
      if (Test-Path $candidate) { $debugger = @{Source=$candidate} }
    }
    if ($ok -and $debugger) {
      $debugArgs = @('-z', $dump)
      if ($SymbolPath) { $debugArgs += @('-y', ($SymbolPath + ';srv*')) }
      $debugArgs += @('-c', '.ecxr; ~* kb; !locks; q')
      & $debugger.Source @debugArgs 2>&1 |
        Out-File -FilePath (Join-Path $OutputDirectory ("stacks-"+$processId+".txt")) -Encoding utf8
    }
  } catch {
    $records += @{id=$processId; error=[string]$_}
  }
}
$records | ConvertTo-Json -Depth 8 | Out-File -FilePath (Join-Path $OutputDirectory 'processes.json') -Encoding utf8
