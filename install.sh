#!/bin/sh
# Solana Sniper installer for Linux (paper trading only). Installs Docker too
# if it is missing, and asks before every step that needs administrator rights:
#   curl -fsSL https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main/install.sh | sh
# Running it again keeps the data and settings. SNIPER_PORT=8790 picks another port.
set -eu
umask 022
main() {
  base="https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main"
  image="ghcr.io/darklordgeo/solana-sniper-app:latest"
  dir="${SNIPER_DIR:-$HOME/.local/share/solana-sniper-app}"
  port="${SNIPER_PORT:-8788}"
  fail() { echo "$*" >&2; exit 1; }

  command -v curl >/dev/null || fail "curl is needed. Install it and run this again."
  [ "$(uname -s)" = Linux ] || fail "This installer is for Linux. On Windows use install.ps1."
  # The script itself arrives on standard input: questions go to the terminal.
  ask() {
    [ "${SNIPER_YES:-}" = 1 ] && { echo "$1 yes"; return 0; }
    { printf '%s [y/N] ' "$1" >/dev/tty; } 2>/dev/null || fail "Run this in a terminal: it has to ask for permission. (SNIPER_YES=1 answers yes to everything.)"
    read -r a </dev/tty || a=
    case "$a" in y|Y|yes|Yes|YES) return 0 ;; *) return 1 ;; esac
  }
  me=$(id -un)
  root() { if [ "$(id -u)" = 0 ]; then "$@"; else command -v sudo >/dev/null || fail "sudo is needed for this step."; sudo "$@"; fi; }
  compose_ok() { docker compose version >/dev/null 2>&1; }

  if ! command -v docker >/dev/null || ! compose_ok; then
    echo "Solana Sniper runs inside Docker, which is missing or incomplete on this PC."
    ask "Install Docker now? It is downloaded from docker.com or your system's packages and needs your administrator password." || fail "Nothing was installed."
    if command -v pacman >/dev/null; then root pacman -S --needed --noconfirm docker docker-compose
    elif command -v zypper >/dev/null; then root zypper --non-interactive install docker docker-compose
    elif command -v apk >/dev/null; then root apk add -U docker docker-cli-compose
    else
      tmp=$(mktemp)
      curl -fsSL https://get.docker.com -o "$tmp" || fail "Could not download Docker's installer."
      root sh "$tmp" || { rm -f "$tmp"; fail "Docker could not be installed automatically. See https://docs.docker.com/engine/install/"; }
      rm -f "$tmp"
    fi
    compose_ok || fail "Docker Compose is still missing: https://docs.docker.com/compose/install/"
  fi

  # As this user, or as administrator if only the permission is missing.
  up() { docker info >/dev/null 2>&1 || { [ "$(id -u)" != 0 ] && sudo docker info >/dev/null 2>&1; }; }
  as=
  if ! docker info >/dev/null 2>&1; then
    if ! up; then
      ask "Docker is not running. Start it now and with every start of this PC?" || fail "Docker has to run first."
      if [ -d /run/systemd/system ]; then root systemctl enable --now docker; else root service docker start; fi
      i=0; until up; do i=$((i + 1)); [ "$i" -lt 30 ] || fail "Docker did not start."; sleep 1; done
    fi
    if ! docker info >/dev/null 2>&1; then
      ask "Let your user $me use Docker? This gives it rights comparable to an administrator." || fail "Without this the application cannot be started."
      root usermod -aG docker "$me"
      # The new right counts from the next login; sudo already sees it.
      as="sudo -u $me"
      $as docker info >/dev/null 2>&1 || fail "Log out and in again, then run this once more."
    fi
  fi

  if [ ! -f "$dir/.env" ]; then
    # The database remembers its first password: a new one would lock the data.
    $as docker volume inspect solana-sniper-app_db >/dev/null 2>&1 &&
      fail "Data of an earlier install exists, but its settings file $dir/.env is missing. Nothing was changed."
    if curl -s -m 2 -o /dev/null "http://127.0.0.1:$port/"; then
      fail "Port $port is in use. Choose another: curl -fsSL $base/install.sh | SNIPER_PORT=8790 sh"
    fi
  fi

  mkdir -p "$dir" "$HOME/.local/bin"
  for f in compose.yml sniper; do
    curl -fsSL "$base/$f" -o "$dir/$f.new" || fail "Could not download $f."
  done
  mv "$dir/compose.yml.new" "$dir/compose.yml"
  mv "$dir/sniper.new" "$dir/sniper"
  chmod +x "$dir/sniper"
  if [ ! -f "$dir/.env" ]; then
    password=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
    (umask 077; printf 'SNIPER_IMAGE=%s\nSNIPER_PORT=%s\nDB_PASSWORD=%s\n' "$image" "$port" "$password" >"$dir/.env")
  fi
  ln -sf "$dir/sniper" "$HOME/.local/bin/sniper"

  mkdir -p "$HOME/.local/share/applications"
  printf '[Desktop Entry]\nType=Application\nName=Solana Sniper (paper trading)\nExec="%s" start\nTerminal=true\nCategories=Office;Finance;\n' "$dir/sniper" >"$HOME/.local/share/applications/solana-sniper-app.desktop"

  if [ -n "$as" ]; then
    $as env SNIPER_NO_WINDOW=1 "$dir/sniper" start
    "$dir/sniper" open
    echo "Log out and in once before you start it yourself the next time."
  else
    "$dir/sniper" start
  fi
  echo "Later: $HOME/.local/bin/sniper start | stop | update | uninstall"
  echo "If live prices do not arrive, add your own Solana service under Settings."
}
# Called last, so a download that breaks off runs nothing.
main
