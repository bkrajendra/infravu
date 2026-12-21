#!/usr/bin/env bash
set -Eeuo pipefail

REPO="${INFRAVU_REPO:-bkrajendra/infravu}"
VERSION="${INFRAVU_VERSION:-latest}"
BINARY_NAME="infravu-agent"
SERVICE_NAME="${INFRAVU_SERVICE_NAME:-infravu-agent}"
SERVICE_NAME="${SERVICE_NAME%.service}"
# Full unit name: older systemd (e.g. SLES 12 / older openSUSE) rejects names
# without the .service suffix with "Failed to issue method call: Invalid argument".
SERVICE_UNIT="${SERVICE_NAME}.service"
LOCAL_BINARY="${INFRAVU_LOCAL_BINARY:-}"

log() {
  printf '[infravu] %s\n' "$*"
}

fail() {
  printf '[infravu] error: %s\n' "$*" >&2
  exit 1
}

trap 'rc=$?; printf "[infravu] error: command failed (exit %s) at line %s: %s\n" "$rc" "$LINENO" "$BASH_COMMAND" >&2' ERR

usage() {
  cat <<'USAGE'
Usage: install.sh [--binary <path>]

Without arguments the agent binary is downloaded from GitHub releases.
If an infravu-agent binary sits next to this script (as in the offline
release zip), it is installed instead and no download is attempted.

  --binary <path>  Install this local agent binary instead of downloading
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --binary)
      [ $# -ge 2 ] || fail "--binary requires a path"
      LOCAL_BINARY="$2"
      shift 2
      ;;
    --binary=*)
      LOCAL_BINARY="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "unknown argument: $1 (see --help)"
      ;;
  esac
done

# Offline package: use the binary shipped next to this script when present.
if [ -z "$LOCAL_BINARY" ] && [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [ -f "${script_dir}/${BINARY_NAME}" ]; then
    LOCAL_BINARY="${script_dir}/${BINARY_NAME}"
  fi
fi

os="$(uname -s)"
arch="$(uname -m)"
asset=""
install_dir=""

case "$os:$arch" in
  Linux:x86_64|Linux:amd64)
    asset="linux-x86_64"
    install_dir="${INFRAVU_INSTALL_DIR:-/usr/local/bin}"
    ;;
  Darwin:arm64|Darwin:aarch64)
    asset="macos-arm64"
    install_dir="${INFRAVU_INSTALL_DIR:-/usr/local/bin}"
    ;;
  *)
    fail "unsupported platform: $os/$arch. Available assets: linux-x86_64 and macos-arm64"
    ;;
esac

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
tmp_binary="${tmp_dir}/${BINARY_NAME}"

if [ -n "$LOCAL_BINARY" ]; then
  [ -f "$LOCAL_BINARY" ] || fail "local binary not found: ${LOCAL_BINARY}"
  log "installing local binary ${LOCAL_BINARY} (no download)"
  cp "$LOCAL_BINARY" "$tmp_binary"
else
  command -v curl >/dev/null 2>&1 || fail "curl is required (or pass --binary <path> for an offline install)"

  if [ "$VERSION" = "latest" ]; then
    download_url="https://github.com/${REPO}/releases/latest/download/${asset}"
  else
    download_url="https://github.com/${REPO}/releases/download/${VERSION}/${asset}"
  fi

  log "downloading ${asset} from ${REPO} (${VERSION})"
  curl --fail --location --show-error --silent "$download_url" --output "$tmp_binary"
fi
chmod 0755 "$tmp_binary"

install_binary() {
  if [ -w "$install_dir" ] || [ -w "$(dirname "$install_dir")" ]; then
    mkdir -p "$install_dir"
    cp "$tmp_binary" "${install_dir}/${BINARY_NAME}"
  else
    command -v sudo >/dev/null 2>&1 || fail "${install_dir} is not writable and sudo is unavailable"
    sudo mkdir -p "$install_dir"
    sudo cp "$tmp_binary" "${install_dir}/${BINARY_NAME}"
    sudo chmod 0755 "${install_dir}/${BINARY_NAME}"
  fi
}

stop_running_agent() {
  command -v pgrep >/dev/null 2>&1 || return 0
  if ! pgrep -x "$BINARY_NAME" >/dev/null 2>&1; then
    return 0
  fi

  command -v pkill >/dev/null 2>&1 || fail "pkill is required to stop the running agent before updating it"
  log "stopping running ${BINARY_NAME} process before replacing the binary"
  if ! pkill -TERM -x "$BINARY_NAME" 2>/dev/null; then
    command -v sudo >/dev/null 2>&1 || fail "sudo is required to stop the running agent"
    sudo pkill -TERM -x "$BINARY_NAME"
  fi

  for _ in 1 2 3 4 5; do
    pgrep -x "$BINARY_NAME" >/dev/null 2>&1 || return 0
    sleep 1
  done

  if pgrep -x "$BINARY_NAME" >/dev/null 2>&1; then
    if ! pkill -KILL -x "$BINARY_NAME" 2>/dev/null; then
      sudo pkill -KILL -x "$BINARY_NAME"
    fi
  fi
}

service_stopped=false
if [ "$os" = "Linux" ] && command -v systemctl >/dev/null 2>&1; then
  if [ -w /etc/systemd/system ]; then
    if systemctl is-active --quiet "$SERVICE_UNIT"; then
      log "stopping systemd service ${SERVICE_NAME} before replacing the binary"
      systemctl stop "$SERVICE_UNIT"
      service_stopped=true
    fi
  else
    command -v sudo >/dev/null 2>&1 || fail "stopping the existing systemd service requires sudo"
    if sudo systemctl is-active --quiet "$SERVICE_UNIT"; then
      log "stopping systemd service ${SERVICE_NAME} before replacing the binary"
      sudo systemctl stop "$SERVICE_UNIT"
      service_stopped=true
    fi
  fi
fi

if [ "$service_stopped" = false ]; then
  stop_running_agent
fi

install_binary
binary_path="${install_dir}/${BINARY_NAME}"

if [ "$os" = "Linux" ] && command -v systemctl >/dev/null 2>&1; then
  service_file="/etc/systemd/system/${SERVICE_UNIT}"
  service_contents="[Unit]
Description=InfraVu resource monitoring agent
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
ExecStart=${binary_path}
Restart=on-failure
RestartSec=5
Environment=MONITOR_HOST=0.0.0.0
Environment=MONITOR_PORT=9100

[Install]
WantedBy=multi-user.target
"

  if [ -w /etc/systemd/system ]; then
    printf '%s' "$service_contents" > "$service_file"
    systemctl daemon-reload
    systemctl enable "$SERVICE_UNIT"
    if systemctl is-active --quiet "$SERVICE_UNIT"; then
      systemctl restart "$SERVICE_UNIT"
    else
      systemctl start "$SERVICE_UNIT"
    fi
  else
    command -v sudo >/dev/null 2>&1 || fail "systemd service installation requires sudo"
    printf '%s' "$service_contents" | sudo tee "$service_file" >/dev/null
    sudo systemctl daemon-reload
    sudo systemctl enable "$SERVICE_UNIT"
    if sudo systemctl is-active --quiet "$SERVICE_UNIT"; then
      sudo systemctl restart "$SERVICE_UNIT"
    else
      sudo systemctl start "$SERVICE_UNIT"
    fi
  fi

  log "installed ${binary_path}"
  log "systemd service ${SERVICE_NAME} is enabled, restarted, and running"
else
  log "installed ${binary_path}"
  log "macOS does not register the agent as a service; restart ${binary_path} if it was already running"
fi

log "agent endpoint: http://127.0.0.1:9100/api/resources"
