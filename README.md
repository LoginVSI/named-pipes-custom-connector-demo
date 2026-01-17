# Named Pipes Demo Custom Connector (PowerShell)

This repository contains an **unsupported demo** “custom connector” intended to showcase **Named Pipes (IPC)** event reporting for **Login Enterprise 6.4+ Custom Connectors**.

It is **not a real remote-connection connector**. The script launches a **dummy window process** (default: `notepad.exe`) and reports lifecycle + diagnostic events to the Launcher over the named pipe channel.

## What this demo shows

- Connecting to the Launcher IPC named pipe (via `VSI_IPC_PIPE_NAME`)
- Receiving the `ConnectionConfiguration` message from the Launcher
- Sending connector → Launcher events:
  - `RemoteConnectionWindowCreated` (optionally with PID)
  - `RemoteConnectionFailure` (fail fast, no waiting on timeouts)
  - `RemoteConnectionWindowClosed`
  - `Custom` breadcrumb events (optional diagnostics)

## Repo contents

- `NamedPipesDemoConnector.ps1` — demo connector script (PowerShell 7.x)
- `docs/screenshots/` — optional screenshots used in this README

> This repo **does not** include the SDK DLL. You obtain it from the Launcher package.

---

## Prerequisites

- **Login Enterprise 6.4+ Launcher** that supports Named Pipes for Custom Connectors
- **PowerShell 7.x** (`pwsh.exe`)
- The **Custom Connector SDK DLL**:
  - `LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll`

### Where to get the SDK DLL

Download the Launcher zip from your Login Enterprise appliance and extract it. Inside the extracted package, locate the **CustomConnectorSDK** folder and copy:

- `LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll`

Only the `.dll` is required for this demo script.

- **Downloading and Installing the Windows Launcher**: https://docs.loginvsi.com/login-enterprise/6.4/configuring-the-windows-launcher#id-(6.4)ConfiguringtheWindowsLauncher-downloading-and-installing-the-windows-launcherDownloadingandInstallingtheWindowsLauncher

---

## Folder layout options (you choose)

### Option A (simple): DLL next to the script
Place both files in the same folder on the Launcher machine:

```
C:\LE-Demos\NamedPipesDemo\
  NamedPipesDemoConnector.ps1
  LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll
```

### Option B (flexible): Script anywhere + pass DLL path explicitly
Put the `.ps1` anywhere and keep the `.dll` anywhere, then pass:

- `-SdkDllPath "C:\path\to\LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll"`

The script defaults to “DLL next to the script” if `-SdkDllPath` is not provided.

---

## Configure the Login Enterprise Custom Connector

In Login Enterprise, configure a **Custom Connector** and set its **Connection command line** to run `pwsh.exe` and this script.

See docs:
- **Named Pipes for Custom Connector**: https://docs.loginvsi.com/login-enterprise/6.4/configuring-connectors-and-connections#id-(6.4)ConfiguringConnectorsandConnections-named-pipes-for-custom-connectorNamedPipesforCustomConnector
- **Custom Connector**: https://docs.loginvsi.com/login-enterprise/6.4/configuring-connectors-and-connections#custom-connector

---

## Recommended demo command lines (copy/paste)

These are intentionally **single-line** examples (useful for the Login Enterprise “Connection command line” field).

### 1) Happy path (main showcase)

**Option A (DLL next to script):**
```text
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -Mode Success -CustomEventCount 3 -CustomEventIntervalSeconds 2 -DurationSeconds 8
```

**Option B (explicit DLL path):**
```text
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -SdkDllPath "C:\Path\To\CustomConnectorSDK\LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll" -Mode Success -CustomEventCount 3 -CustomEventIntervalSeconds 2 -DurationSeconds 8
```

What you should see:
- `Custom` events (breadcrumbs)
- `RemoteConnectionWindowCreated` with PID
- `RemoteConnectionWindowClosed`

### 2) Fail fast before the window exists (shows “no timeout waiting”)

**Option A (DLL next to script):**
```text
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -Mode FailBeforeWindow
```

**Option B (explicit DLL path):**
```text
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -SdkDllPath "C:\Path\To\CustomConnectorSDK\LoginEnterprise.Launcher.Connectors.Custom.Ipc.dll" -Mode FailBeforeWindow
```

What you should see:
- `RemoteConnectionFailure` is reported immediately

---

## Additional demo modes (optional)

```text
# Fail after the window is created (reports Created + breadcrumbs + Failure)
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -Mode FailAfterWindow -CustomEventCount 3 -CustomEventIntervalSeconds 2

# Created event WITHOUT PID (shows behavior when PID is omitted)
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -Mode CreatedNoPid -CustomEventCount 3 -CustomEventIntervalSeconds 2 -DurationSeconds 8

# Only Custom events (no window created)
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -File "C:\LE-Demos\NamedPipesDemo\NamedPipesDemoConnector.ps1" -Mode CustomOnly -CustomEventCount 5 -CustomEventIntervalSeconds 1
```

---

## Screenshots

### Happy path
![Happy path connection command line](docs/screenshots/happyPathCCL.png)
![Happy path events](docs/screenshots/happyPathEvents.png)

### Fail fast
![Fast fail connection command line](docs/screenshots/fastFailCCL.png)
![Fast fail events and log](docs/screenshots/fastFailEventsAndLog.png)

---

## Viewing events and notifications

- **Viewing All Events**: https://docs.loginvsi.com/login-enterprise/6.4/viewing-all-events  
  Use this to find the custom / lifecycle events produced by the demo.

- **Managing Notifications**: https://docs.loginvsi.com/login-enterprise/6.4/managing-notifications  
  Use this if you want to configure email alerting driven by events (in general).