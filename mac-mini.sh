#!/bin/bash
# From the repository root run bash mac-mini.sh
# First run downloads Python dependencies, the frontend and a local model.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Run this launcher on macOS." >&2
  exit 1
fi
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
node_ok() {
  command -v node >/dev/null && command -v npx >/dev/null &&
    node -e 'const [a,b]=process.versions.node.split(".").map(Number); process.exit(a>22 || (a===22 && b>=22) ? 0 : 1)'
}
missing=()
command -v uv >/dev/null || missing+=(uv)
node_ok || missing+=(node)
command -v ollama >/dev/null || missing+=(ollama)
if (( ${#missing[@]} )); then
  echo "Required packages missing or outdated: ${missing[*]}"
  if ! command -v brew >/dev/null; then
    echo "Install Homebrew from https://brew.sh or install the listed tools manually (Node 22.22+). Then rerun."
    exit 1
  fi
  read -r -p "Install these with Homebrew? [y/N] " answer
  [[ "$answer" == y || "$answer" == Y ]] || exit 1
  brew install "${missing[@]}"
  hash -r
fi
node_ok || { echo "Activate Node 22.22+ with npx and retry."; exit 1; }
export OLLAMA_HOST=http://127.0.0.1:11434
export OMNIROUTE_LOCAL_FALLBACK=qwen3.5:2b
ready() { curl --noproxy '*' -fsS --max-time 2 "$OLLAMA_HOST/api/tags" >/dev/null 2>&1; }
pid=''
cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
}
trap cleanup EXIT
if ! ready; then
  ollama serve &
  pid=$!
  for ((i=0;i<30;i++)); do ready && break; sleep 1; done
  ready || { echo "Ollama did not start on port 11434."; exit 1; }
fi
ollama show "$OMNIROUTE_LOCAL_FALLBACK" >/dev/null 2>&1 || ollama pull "$OMNIROUTE_LOCAL_FALLBACK"
uv sync --locked --python 3.12 --extra desktop --extra voice --extra ultron-desktop --extra browser
if [[ ! -x frontend/node_modules/.bin/vite || frontend/package-lock.json -nt frontend/node_modules/.mac-ready || ! -f frontend/node_modules/.mac-ready ]]; then
  (cd frontend && npx -y npm@11.19.0 ci && touch node_modules/.mac-ready)
fi
export OPENJARVIS_CONFIG="$HOME/.openjarvis/mac-mini.toml"
mkdir -p "$HOME/.openjarvis"
if [[ ! -e "$OPENJARVIS_CONFIG" ]]; then
  (umask 077; set -C; cat > "$OPENJARVIS_CONFIG" <<'TOML'
[engine]
default = "ollama"
[intelligence]
default_model = "qwen3.5:2b"
[telemetry]
enabled = false
TOML
  )
fi
echo "Open http://127.0.0.1:5173/ultron when ready. Keep Terminal open. Press Ctrl+C to stop the interface."
.venv/bin/ultron gui
