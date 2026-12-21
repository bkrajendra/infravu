# InfraVu

InfraVu is an open source infrastructure inventory manager and resource monitor for data centers, hosts, and virtual machines.

The project has two cooperating parts:

- **Web app**: a React and Tailwind CSS interface that maintains inventory locally in the browser.
- **Agent**: a Rust service installed on servers and VMs that exposes host and virtual machine resource details through APIs.

![Rust builds](https://github.com/bkrajendra/infravu/actions/workflows/rust.yml/badge.svg)
![Web deployment](https://github.com/bkrajendra/infravu/actions/workflows/deploy.yml/badge.svg)

## Get started

InfraVu has a web dashboard and a lightweight agent. Install the agent on a host, start the dashboard, and register the host using its agent endpoint.

### 1. Install the agent

On Linux or macOS:

```bash
curl --fail --location https://raw.githubusercontent.com/bkrajendra/infravu/main/scripts/install.sh | bash
```

On Windows PowerShell:

```powershell
irm https://raw.githubusercontent.com/bkrajendra/infravu/main/scripts/install.ps1 | iex
```

Linux registers or updates the `infravu-agent` systemd service on port `9100`. macOS and Windows install the binary without registering a service.

### Offline install (servers without internet access)

Each GitHub release has a zip for each platform. The zip contains the agent binary and the installer. When the binary is next to the installer, the installer uses it and downloads nothing.

| Platform | Release asset | Contents |
| --- | --- | --- |
| Linux x86_64 | `infravu-agent-linux-x86_64.zip` | `infravu-agent`, `install.sh` |
| macOS arm64 | `infravu-agent-macos-arm64.zip` | `infravu-agent`, `install.sh` |
| Windows x86_64 | `infravu-agent-windows-x86_64.zip` | `infravu-agent.exe`, `install.ps1` |

1. On a machine with internet access, download the zip for the server's platform from the [Releases page](https://github.com/bkrajendra/infravu/releases/latest).
2. Copy it to the server, for example with `scp` or a USB drive:

   ```bash
   scp infravu-agent-linux-x86_64.zip user@server:/tmp/
   ```

3. On the server, extract the zip and run the installer:

   ```bash
   cd /tmp
   unzip infravu-agent-linux-x86_64.zip
   cd infravu-agent-linux-x86_64
   sudo bash install.sh
   ```

   If `unzip` is not installed, use `python3 -m zipfile -e infravu-agent-linux-x86_64.zip .` or `bsdtar -xf infravu-agent-linux-x86_64.zip`. Or extract the zip on another machine and copy the extracted folder to the server.

   On Windows PowerShell:

   ```powershell
   Expand-Archive .\infravu-agent-windows-x86_64.zip -DestinationPath .
   cd .\infravu-agent-windows-x86_64
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

The offline install does the same things as the online one: on Linux it registers the systemd service, and it stops any agent that is already running. To update an offline server, repeat these steps with the newer zip.

The installer can also use an agent binary stored anywhere on the server:

```bash
sudo bash install.sh --binary /path/to/infravu-agent          # or INFRAVU_LOCAL_BINARY=/path/to/infravu-agent
```

```powershell
.\install.ps1 -Binary C:\path\to\infravu-agent.exe            # or $env:INFRAVU_LOCAL_BINARY
```

### 2. Start the dashboard

From the repository root:

```bash
pnpm install
pnpm dev
```

Open the Vite URL shown in the terminal, select **Add server**, and enter the host address, port `9100`, and resource path `/api/resources`.

### Updating an existing agent

Run the same installer again. It replaces the binary and restarts an existing Linux systemd service. On macOS, restart the manually running process after installation. On Windows, the installer stops an existing `infravu-agent` process before replacing the executable.

If you need to stop the agent manually before updating:

```bash
# Linux
sudo systemctl stop infravu-agent

# macOS or a manually started Linux process
pkill -x infravu-agent
```

```powershell
Stop-Process -Name infravu-agent -Force
```

## User guide

The dashboard stores the inventory list locally in the browser. Use the Servers table to search, filter, refresh health, export inventory, or open a server dashboard. The server dashboard provides host resource details and a Virtual Machines view when libvirt data is available.


## Repository layout

```text
.
├── apps/
│   └── web/              # React + Vite + Tailwind frontend
├── services/
│   └── agent/            # Rust resource monitoring agent
├── docs/                 # Product and design notes
├── scripts/              # Agent installation scripts
├── Cargo.toml            # Cargo workspace definition
├── package.json          # Root JavaScript scripts
├── pnpm-workspace.yaml   # pnpm workspace definition
└── .github/workflows/    # Build, release, and deployment automation
```

## Developer setup

### Prerequisites

- Node.js 22 or newer
- pnpm 11.25.0 or newer
- Rust stable and Cargo
- `curl` and Bash for the Unix installer

Install frontend dependencies from the repository root with `pnpm install`, then use `pnpm dev` to start the web app locally.

## Common commands

| Command | Purpose |
| --- | --- |
| `pnpm dev` | Start the frontend development server |
| `pnpm build` | Build the frontend for production |
| `pnpm preview` | Preview the production frontend build |
| `pnpm agent:check` | Type-check the Rust agent |
| `pnpm agent:build` | Build the Rust agent |
| `pnpm agent:test` | Run Rust agent tests |
| `pnpm check` | Build the frontend and check the Rust agent |
| `cargo build --release -p linux-resource-monitor` | Build a release agent binary |

Commands can also be run inside `apps/web` or `services/agent` when package-specific workflows are more convenient.

## Product model

InfraVu organizes infrastructure in this hierarchy:

```text
Data center
└── Host
    ├── Host resources
    └── Virtual machines
        └── VM resources
```

The frontend currently stores the inventory list locally and includes the UI surfaces needed to manage hosts and view resource information. Agent API integration, live synchronization, authentication, and persistence beyond the browser are planned for Phase 2.

## Development principles

- Keep the web app and agent independently buildable and deployable.
- Prefer explicit API contracts between the agent and frontend.
- Keep local inventory data usable when agents are unavailable.
- Add focused tests as shared behavior and API contracts are introduced.

## Contributing

Create a focused branch, make the smallest coherent change, and run `pnpm check` before opening a pull request. Changes to the web app should include the relevant UI or browser-state validation; changes to the agent should include Rust tests where behavior changes.

## License

A project license will be selected before the first public release.
