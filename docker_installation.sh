#!/usr/bin/env bash
# Robust Docker clean uninstall + install (prefers docker-ce; falls back to docker.io on focal)
# Works on Ubuntu/Debian and common derivatives (Mint/Pop)
set -Eeuo pipefail
IFS=$'\n\t'

START_TS="$(date +%F_%H%M%S)"
LOG="/tmp/docker_reinstall_${START_TS}.log"
STEP="(init)"
exec > >(tee -a "$LOG") 2>&1

red()  { printf "\033[1;31m%s\033[0m\n" "$*"; }
ylw()  { printf "\033[1;33m%s\033[0m\n" "$*"; }
blu()  { printf "\033[1;34m%s\033[0m\n" "$*"; }
grn()  { printf "\033[1;32m%s\033[0m\n" "$*"; }

on_error() {
  local exit_code=$?
  red "\n[FAIL] Step: ${STEP}"
  red "       Exit code: ${exit_code}"
  red "       Line: ${BASH_LINENO[0]}"
  ylw "Log saved at: $LOG"
  ylw "Tip: sudo bash -x $0"
  exit $exit_code
}
trap on_error ERR

on_exit() {
  local code=$?
  if (( code == 0 )); then
    grn "\n[OK] Completed successfully."
  else
    red "\n[EXIT] Aborted with code $code. See log: $LOG"
  fi
}
trap on_exit EXIT

step() { STEP="$1"; blu "\n[STEP] $STEP"; }

retry() {
  # retry <max_tries> <delay_seconds> [--] <cmd...>
  local tries=$1; shift
  local delay=$1; shift
  if [[ "${1:-}" == "--" ]]; then shift; fi
  local i
  for ((i=1; i<=tries; i++)); do
    if "$@"; then return 0; fi
    ylw "Attempt $i/$tries failed for: $*"
    sleep "$delay"
  done
  return 1
}

cmd_exists() { command -v "$1" >/dev/null 2>&1; }

require_root() {
  step "Check root privileges"
  if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    red "Run as root: sudo $0"
    exit 1
  fi
}

detect_user() {
  step "Detect invoking user"
  if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
    REAL_USER="$SUDO_USER"
  else
    REAL_USER="$(logname 2>/dev/null || echo root)"
  fi
  echo "REAL_USER=$REAL_USER"
}

detect_distro() {
  step "Detect distro and codename"
  . /etc/os-release
  DOCKER_BASE="$ID"
  DOCKER_CODENAME="${VERSION_CODENAME:-}"

  if echo "${ID_LIKE:-}" | grep -qi ubuntu || [[ "${ID:-}" =~ (linuxmint|pop) ]]; then
    DOCKER_BASE="ubuntu"
    DOCKER_CODENAME="${UBUNTU_CODENAME:-$DOCKER_CODENAME}"
  fi

  case "$DOCKER_BASE" in
    ubuntu)
      if ! [[ "$DOCKER_CODENAME" =~ ^(focal|jammy|noble|oracular)$ ]]; then
        ylw "Non-standard Ubuntu codename: '$DOCKER_CODENAME' (ID=$ID VERSION_ID=$VERSION_ID)"
        case "$VERSION_ID" in
          20.*) DOCKER_CODENAME="focal" ;;
          21.*|22.*) DOCKER_CODENAME="jammy" ;;
          23.*|24.*) DOCKER_CODENAME="noble" ;;
          *) DOCKER_CODENAME="jammy" ;;
        esac
        ylw "Using codename: $DOCKER_CODENAME"
      fi
      ;;
    debian)
      if ! [[ "$DOCKER_CODENAME" =~ ^(bullseye|bookworm|trixie)$ ]]; then
        ylw "Non-standard Debian codename: '$DOCKER_CODENAME' => using 'bookworm'"
        DOCKER_CODENAME="bookworm"
      fi
      ;;
    *)
      ylw "Unrecognized ID='$ID' -> trying as-is with codename='$DOCKER_CODENAME'"
      ;;
  esac
  echo "BASE=$DOCKER_BASE CODENAME=$DOCKER_CODENAME ARCH=$(dpkg --print-architecture)"
}

uninstall_snap() {
  step "Remove snap docker (if present)"
  if cmd_exists snap && snap list 2>/dev/null | grep -q '^docker\s'; then
    systemctl stop --now snap.docker.dockerd.service 2>/dev/null || true
    retry 3 2 snap remove --purge docker || true
    if snap saved 2>/dev/null | grep -q docker; then
      snap saved | awk '/docker/ {print $1}' | while read -r ID; do
        [ -n "$ID" ] && snap forget "$ID" || true
      done
    fi
  else
    echo "No snap docker found."
  fi
}

purge_apt_docker() {
  step "Purge apt docker packages (if any)"
  retry 3 2 apt-get update -y || true
  apt-get purge -y docker.io docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || true
  apt-get autoremove -y || true
  apt-get autoclean -y || true
}

remove_residuals() {
  step "Remove residual files"
  rm -rf /var/lib/docker || true
  rm -rf /var/lib/containerd || true
  rm -f /var/run/docker.sock || true
  rm -rf /var/snap/docker || true
  if getent group docker >/dev/null 2>&1; then
    groupdel docker || true
  fi
}

disable_broken_repos_temporarily() {
  step "Detect and temporarily disable broken third-party repos"
  # Si apt update devuelve GPG/EXPKEYSIG, comenta esas entradas para esta ejecución
  set +e
  local TMPUP="/tmp/apt_update_${START_TS}.log"
  apt-get update 2>&1 | tee "$TMPUP"
  local code=${PIPESTATUS[0]}
  set -e

  if grep -Eq 'EXPKEYSIG|NO_PUBKEY|The following signatures were invalid' "$TMPUP"; then
    ylw "Broken repos detected. Temporarily disabling them…"
    # Detectar líneas problematicas de sources y comentarlas
    awk '
      /Get:|Hit:|Ign:|Err:/ {print}
    ' "$TMPUP" >/dev/null 2>&1

    # Heurístico: deshabilitar MiKTeX y otros terceron con fallo de firma
    for f in /etc/apt/sources.list.d/*.list /etc/apt/sources.list; do
      [ -e "$f" ] || continue
      if grep -qEi 'miktex|ctan|texlive|unstable|testing' "$f"; then
        ylw "Commenting entries in: $f"
        sed -i.bak '/miktex\|ctan/ s/^[[:space:]]*deb/# deb/' "$f" || true
      fi
    done

    retry 3 3 apt-get update -y
  else
    echo "No GPG signature problems detected."
  fi
}

setup_repo() {
  step "Install prerequisites and add official Docker repo"
  retry 3 2 apt-get install -y ca-certificates curl gnupg lsb-release

  install -m 0755 -d /etc/apt/keyrings
  retry 3 2 bash -c \
    "curl -fsSL https://download.docker.com/linux/${DOCKER_BASE}/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg"
  chmod a+r /etc/apt/keyrings/docker.gpg

  cat >/etc/apt/sources.list.d/docker.list <<EOF
deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${DOCKER_BASE} ${DOCKER_CODENAME} stable
EOF

  echo "Repo file:"
  cat /etc/apt/sources.list.d/docker.list

  retry 3 3 apt-get update -y
}

validate_and_install() {
  step "Validate docker-ce availability"
  local candidate
  candidate="$(apt-cache policy docker-ce | awk '/Candidate:/ {print $2}')"
  echo "docker-ce Candidate: ${candidate:-<none>}"

  if [[ -n "${candidate:-}" && "${candidate}" != "(none)" ]]; then
    step "Install Docker Engine (docker-ce) + Buildx + Compose v2"
    retry 3 3 apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  else
    ylw "No candidate for docker-ce. Falling back to Ubuntu package 'docker.io'."
    step "Install docker.io (Ubuntu repo) + compose plugin if available"
    retry 3 3 apt-get install -y docker.io || {
      red "Failed to install docker.io"
      exit 3
    }
    # compose v2 plugin (si existe en focal-backports o PPA)
    apt-get install -y docker-compose-plugin || true
  fi

  systemctl enable --now docker || true
}

post_install() {
  step "Add user to docker group and quick test"
  getent group docker >/dev/null 2>&1 || groupadd docker || true
  usermod -aG docker "$REAL_USER" || true

  echo "Versions:"
  docker --version || true
  if command -v containerd >/dev/null 2>&1; then containerd --version || true; fi

  echo "Running hello-world (may need network):"
  if ! docker run --rm hello-world; then
    ylw "hello-world failed (maybe group not active yet or network). Not fatal."
    ylw "Check: sudo systemctl status docker"
  fi

  grn "Done. Re-login so user '$REAL_USER' can use docker without sudo."
  ylw "Full log: $LOG"
}

# main
require_root
detect_user
detect_distro
uninstall_snap
purge_apt_docker
remove_residuals
disable_broken_repos_temporarily
setup_repo
validate_and_install
post_install
