#!/bin/bash
#
# Starts the worker's background services if they aren't running yet.
# Runs from ~/.bashrc (every new shell) and from Termux:Boot, so it must be
# safe to run any number of times. Pass --quiet to skip the banner and the
# storage permission prompt.

QUIET=no
[ "$1" = "--quiet" ] && QUIET=yes

# Function to print a formatted message
print_message() {
  [ "$QUIET" = yes ] && return 0
  echo
  echo "--------------------------------------------------"
  echo "$1"
  echo "--------------------------------------------------"
}

export SVDIR="$PREFIX/var/service"
export LOGDIR="$PREFIX/var/log"

# True once runsv supervises the service (up to ~5 s after runsvdir starts).
service_ready() {
  local i
  for i in $(seq 1 20); do
    sv status "$1" >/dev/null 2>&1 && return 0
    sleep 0.25
  done
  return 1
}

# Start a service under termux-services, or directly if that isn't possible.
# $1 service name, $2 pgrep arguments that find a running copy, $3... fallback command.
ensure_running() {
  local name="$1" match="$2"
  shift 2
  # shellcheck disable=SC2086 # $match holds pgrep options and a pattern
  if pgrep $match >/dev/null; then
    return 0
  fi
  if [ -d "$SVDIR/$name" ] && command -v sv-enable >/dev/null && service_ready "$name"; then
    sv-enable "$name" >/dev/null && return 0
  fi
  nohup "$@" >> "$HOME/$name.log" 2>&1 &
}

# Keep Android from suspending Termux; in the background because it is slow.
(termux-wake-lock >/dev/null 2>&1 &)

# Start the runit supervisor if no login shell has done it yet.
if command -v service-daemon >/dev/null && ! pgrep -x runsvdir >/dev/null; then
  (service-daemon start >/dev/null 2>&1 &)
fi

print_message "Starting SSH server and worker publisher..."
ensure_running sshd "-x sshd" sshd -D -e
ensure_running publish-worker "-f python.*publish_worker\.py" python -u "$HOME/publish_worker.py"

# Check if Termux storage is already set up (it asks for a permission, so only interactively)
if [ "$QUIET" = no ] && [ -z "$(ls -A ~/storage)" ]; then
  print_message "Setting up Termux storage..."
  termux-setup-storage

  # Create a symlink for llama.cpp cache
  mkdir -p ~/storage/dcim/llama.cpp
  ln -sfn ~/storage/dcim/llama.cpp /data/data/com.termux/files/home/.cache/llama.cpp
fi

[ "$QUIET" = no ] && command -v fastfetch >/dev/null && fastfetch
exit 0
