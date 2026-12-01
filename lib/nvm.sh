# Shared interactive and noninteractive Node selection. No downloads here.
nv_nvm_load() {
  export NVM_DIR="${ENVY_NVM_DIR:-$HOME/.nvm}"
  if [ ! -r "$NVM_DIR/nvm.sh" ]; then
    printf '%s\n' 'Managed nvm is missing; run envy upgrade --only nvm' >&2
    return 1
  fi
  . "$NVM_DIR/nvm.sh" --no-use
}

nv_nvm_select() {
  local requested
  requested=""
  if [ "${1:-}" != --default ]; then
    requested="$(nvm_find_nvmrc)"
  fi
  if [ -n "$requested" ]; then
    if ! nvm use --silent; then
      nvm deactivate --silent >/dev/null 2>&1 || true
      printf '%s\n' 'Project Node is unavailable; run nvm install from this project.' >&2
      return 1
    fi
  else
    nvm use --silent default
  fi
}

nv_nvm_loaded() {
  type nvm_find_nvmrc >/dev/null 2>&1
}

# Interactive shells defer nvm. The generated environment already places the
# default runtime first on PATH, and sourcing nvm starts many subprocesses, so
# load it only for project selection or an explicit nvm command.
nv_nvm_lazy() {
  export NVM_DIR="${ENVY_NVM_DIR:-$HOME/.nvm}"
  if [ ! -r "$NVM_DIR/nvm.sh" ]; then
    printf '%s\n' 'Managed nvm is missing; run envy upgrade --only nvm' >&2
    return 1
  fi
  if ! nv_nvm_loaded; then
    nvm() {
      unset -f nvm
      nv_nvm_load && nvm "$@"
    }
  fi
}

# Interactive selection on startup and directory changes. Reselect only when the
# applicable .nvmrc or its contents change; leaving a project restores the
# default. An explicit `nvm use` therefore persists until the project changes.
nv_nvm_auto() {
  local requested key
  requested="$(nv_node_find_project)"
  key=""
  if [ -n "$requested" ]; then
    key="$requested:$(<"$requested")"
  fi
  if [ "${_nv_nvm_selection+set}" = set ]; then
    [ "$key" != "$_nv_nvm_selection" ] || return 0
  elif [ -z "$key" ] && [ -n "${ENVY_NODE_BIN:-}" ] \
      && [ "$(command -v node 2>/dev/null)" = "$ENVY_NODE_BIN/node" ]; then
    _nv_nvm_selection=""
    return 0
  fi
  _nv_nvm_selection="$key"
  nv_nvm_loaded || nv_nvm_load || return 1
  nv_nvm_select
}

# System selection cannot interpret nvm's project requirements. Detect them
# without loading nvm, including when nvm is intentionally not installed.
nv_node_find_project() {
  local directory="$PWD"
  while :; do
    if [ -f "$directory/.nvmrc" ]; then
      printf '%s\n' "$directory/.nvmrc"
      return
    fi
    [ "$directory" != / ] || break
    directory="${directory%/*}"
    [ -n "$directory" ] || directory=/
  done
}
