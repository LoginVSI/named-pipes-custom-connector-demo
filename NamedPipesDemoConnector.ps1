<# 
NamedPipesDemoConnector.ps1
Demo “custom connector” showcasing Login Enterprise 6.4+ Named Pipes (IPC) events.

This is a demo script (NOT a real remote-connection connector). It launches a dummy window
(default: notepad.exe) and reports Named Pipes events to the Launcher.

Requires: PowerShell 7.x (pwsh)
#>

[CmdletBinding()]
param(
  [ValidateSet("Success","FailBeforeWindow","FailAfterWindow","CreatedNoPid","CustomOnly")]
  [string]$Mode = "Success",

  # Visible dummy “remote window” process to launch for PID tracking demo
  [string]$WindowExe = "notepad.exe",

  # Optional args for the dummy window process
  [string]$WindowArgs = "",

  # How many custom breadcrumb events to send
  [int]$CustomEventCount = 3,

  # Seconds between breadcrumb events
  [int]$CustomEventIntervalSeconds = 2,

  # Total “session time” before closing the dummy window (Success / CreatedNoPid)
  [int]$DurationSeconds = 8,

  # If set, do NOT auto-close the window; wait for user to close it
  [switch]$WaitForUserClose,

  # If set, print config details (safe subset only)
  [switch]$PrintConfig,

  # Optional: explicit path to LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll
  # If not provided, script expects the DLL in the same folder as this .ps1
  [string]$SdkDllPath = ""
)

$ErrorActionPreference = "Stop"

function Write-Info($msg) { Write-Host "[INFO]  $msg" }
function Write-Warn($msg) { Write-Host "[WARN]  $msg" }
function Write-Err ($msg) { Write-Host "[ERROR] $msg" }

# --- Guardrails: require PowerShell 7.x ---
if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
  Write-Err "This demo script is intended for PowerShell 7.x (pwsh). Current: $($PSVersionTable.PSEdition) $($PSVersionTable.PSVersion)"
  exit 12
}

# --- Resolve DLL path (flexible) ---
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SdkDll = if ([string]::IsNullOrWhiteSpace($SdkDllPath)) {
  Join-Path $ScriptDir "LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll"
} else {
  $SdkDllPath
}

if (-not (Test-Path $SdkDll)) {
  Write-Err "SDK DLL not found at: $SdkDll"
  Write-Err "Either place LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll next to this .ps1 OR pass -SdkDllPath <full path to dll>."
  exit 13
}

# --- Load SDK assembly ---
try {
  Add-Type -Path $SdkDll | Out-Null
  Write-Info "Loaded SDK DLL: $SdkDll"
} catch {
  Write-Err "Failed to load SDK DLL. $($_.Exception.Message)"
  exit 14
}

# --- Client + remote process holder ---
$launcherClient = $null
$remoteProc = $null

# --- Safe send wrappers (demo should never hard-crash mid-send) ---
function Safe-SendCustom([string]$message) {
  try { $launcherClient.SendCustomEventAsync($message).GetAwaiter().GetResult() } catch { Write-Warn "SendCustomEvent failed: $($_.Exception.Message)" }
}
function Safe-SendCreated([Nullable[int]]$processId, [string]$message) {
  try { $launcherClient.SendRemoteConnectionWindowCreatedAsync($processId, $message).GetAwaiter().GetResult() } catch { Write-Warn "SendRemoteConnectionWindowCreated failed: $($_.Exception.Message)" }
}
function Safe-SendClosed([string]$message) {
  try { $launcherClient.SendRemoteConnectionWindowClosedAsync($message).GetAwaiter().GetResult() } catch { Write-Warn "SendRemoteConnectionWindowClosed failed: $($_.Exception.Message)" }
}
function Safe-SendFailure([string]$message) {
  try { $launcherClient.SendRemoteConnectionFailureAsync($message).GetAwaiter().GetResult() } catch { Write-Warn "SendRemoteConnectionFailure failed: $($_.Exception.Message)" }
}

function Emit-Breadcrumbs([string]$prefix) {
  $count = [Math]::Max(1, $CustomEventCount)
  for ($i = 1; $i -le $count; $i++) {
    Safe-SendCustom ("{0} ({1}/{2})" -f $prefix, $i, $count)
    Start-Sleep -Seconds ([Math]::Max(1, $CustomEventIntervalSeconds))
  }
}

function Close-DummyWindow() {
  if (-not $remoteProc) { return }
  try {
    if (-not $remoteProc.HasExited) {
      $null = $remoteProc.CloseMainWindow()
      Start-Sleep -Seconds 1
    }
  } catch { }
  try {
    if (-not $remoteProc.HasExited) {
      Stop-Process -Id $remoteProc.Id -Force
    }
  } catch { }
}

try {
  # Prove the Named Pipe env var exists (safe to print; not a secret)
  Write-Info "VSI_IPC_PIPE_NAME = '$env:VSI_IPC_PIPE_NAME'"

  # Connect to launcher via env var VSI_IPC_PIPE_NAME
  Write-Info "Connecting to Launcher IPC pipe (SDK)..."
  $launcherClient = [LoginEnterprise.Launcher.Connectors.Custom.Ipc.Client.LauncherIpcClient]::ConnectToLauncherAsync(10).GetAwaiter().GetResult()
  Write-Info "Connected to Launcher pipe."

  # Read ConnectionConfiguration (first message from launcher after connect)
  Write-Info "Waiting for ConnectionConfiguration..."
  $config = $launcherClient.WaitForConnectionConfigurationAsync([System.Threading.CancellationToken]::None).GetAwaiter().GetResult()
  if ($null -eq $config) { throw "Did not receive ConnectionConfiguration from Launcher." }

  Safe-SendCustom "Received ConnectionConfiguration from Launcher (named pipe)."

  if ($PrintConfig) {
    Write-Info "Config received (safe subset):"
    Write-Host "  sessionId: $($config.SessionId)"
    Write-Host "  host:      $($config.Host)"
    if ($config.PSObject.Properties.Name -contains "Resource") {
      Write-Host "  resource:  $($config.Resource)"
    }
    Write-Host "  username:  $($config.Username)"
    Write-Host "  domain:    $($config.Domain)"
    # Do NOT print password or secure fields
  }

  switch ($Mode) {

    "CustomOnly" {
      Safe-SendCustom "Mode=CustomOnly: emitting diagnostic events without creating a remote window."
      Emit-Breadcrumbs "CustomOnly: still alive"
      Safe-SendClosed "CustomOnly: completed (explicit RemoteConnectionWindowClosed)."
      exit 0
    }

    "FailBeforeWindow" {
      Safe-SendCustom "Mode=FailBeforeWindow: simulating a failure before any remote window is created."
      Start-Sleep -Seconds 1
      Safe-SendFailure "FailBeforeWindow: simulated connection failure (no window created)."
      exit 2
    }

    "FailAfterWindow" {
      Safe-SendCustom "Mode=FailAfterWindow: launching dummy remote window process..."
      $remoteProc = Start-Process -FilePath $WindowExe -ArgumentList $WindowArgs -PassThru

      Safe-SendCustom ("Dummy window launched: exe='{0}' pid={1}" -f $WindowExe, $remoteProc.Id)
      Safe-SendCreated $remoteProc.Id "RemoteConnectionWindowCreated: dummy remote window created (PID provided)."

      Emit-Breadcrumbs "FailAfterWindow: session running"
      Safe-SendFailure "FailAfterWindow: simulated mid-session drop after window creation."

      Close-DummyWindow
      exit 3
    }

    "CreatedNoPid" {
      Safe-SendCustom "Mode=CreatedNoPid: launching dummy remote window process (but omitting PID in WindowCreated event)."
      $remoteProc = Start-Process -FilePath $WindowExe -ArgumentList $WindowArgs -PassThru

      Safe-SendCustom ("Dummy window launched: exe='{0}' pid={1}" -f $WindowExe, $remoteProc.Id)
      Safe-SendCreated $null "RemoteConnectionWindowCreated: dummy remote window created (PID intentionally omitted)."

      Emit-Breadcrumbs "CreatedNoPid: session running"

      if ($WaitForUserClose) {
        Write-Info "Waiting for user to close the dummy window (pid=$($remoteProc.Id))..."
        $remoteProc.WaitForExit()
      } else {
        Start-Sleep -Seconds ([Math]::Max(1, $DurationSeconds))
        Close-DummyWindow
      }

      Safe-SendClosed "CreatedNoPid: RemoteConnectionWindowClosed sent after dummy window exit."
      exit 0
    }

    "Success" {
      Safe-SendCustom "Mode=Success: launching dummy remote window process..."
      $remoteProc = Start-Process -FilePath $WindowExe -ArgumentList $WindowArgs -PassThru

      Safe-SendCustom ("Dummy window launched: exe='{0}' pid={1}" -f $WindowExe, $remoteProc.Id)
      Safe-SendCreated $remoteProc.Id "RemoteConnectionWindowCreated: dummy remote window created (PID provided)."

      Emit-Breadcrumbs "Success: session healthy"

      if ($WaitForUserClose) {
        Write-Info "Waiting for user to close the dummy window (pid=$($remoteProc.Id))..."
        $remoteProc.WaitForExit()
      } else {
        Start-Sleep -Seconds ([Math]::Max(1, $DurationSeconds))
        Close-DummyWindow
      }

      Safe-SendClosed "Success: RemoteConnectionWindowClosed sent after dummy window exit."
      exit 0
    }
  }

} catch {
  $msg = $_.Exception.Message
  Write-Err "Unhandled exception: $msg"

  # Best-effort notify launcher
  if ($launcherClient) {
    Safe-SendFailure ("Unhandled exception in connector: {0}" -f $msg)
  }

  exit 99
} finally {
  # Best-effort cleanup
  try { Close-DummyWindow } catch { }
  try { if ($launcherClient) { $launcherClient.DisposeAsync().GetAwaiter().GetResult() } } catch { }
}
