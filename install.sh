#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HOME/.mcp/repo-tool"
BIN="$ROOT/bin/repo-mcp"
CODEX_CONFIG="$HOME/.codex/config.toml"
CLAUDE_CONFIG="$HOME/.claude.json"

NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
if [ "$NODE_MAJOR" -lt 20 ]; then
  echo "Need Node >= 20 (have ${NODE_MAJOR})"
  exit 1
fi
command -v git >/dev/null || { echo "Need git on PATH"; exit 1; }
if ! command -v rg >/dev/null; then
  echo "Warning: ripgrep not found on PATH. Installation will continue, but the grep tool will use a slower fallback."
fi

mkdir -p "$ROOT/bin" "$ROOT/repos"

if [ ! -f "$ROOT/registry.json" ]; then
  printf '{\n  "version": 1,\n  "repos": []\n}\n' > "$ROOT/registry.json"
fi

rm -rf "$ROOT/src" "$ROOT/dist"
cp -R "$SRC_DIR/src" "$ROOT/"
cp "$SRC_DIR/package.json" "$ROOT/"
cp "$SRC_DIR/tsconfig.json" "$ROOT/"

cd "$ROOT"
npm install --silent
npm run build --silent

cat > "$BIN" <<EOF
#!/usr/bin/env node
import('$ROOT/dist/index.js');
EOF
chmod +x "$BIN"

node -e "
const fs = require('fs');
const pathMod = require('path');

function registerCodex(path, bin) {
  const section = '[mcp_servers.repo-mcp]';
  const block = section + '\ncommand = ' + JSON.stringify(bin) + '\nargs = []\n';

  fs.mkdirSync(pathMod.dirname(path), { recursive: true });
  let content = '';
  if (fs.existsSync(path)) {
    content = fs.readFileSync(path, 'utf8');
  }

  if (content.includes(section)) {
    console.log('repo-mcp already registered in ' + path);
    return;
  }

  const normalized = content.length === 0 ? '' : content.replace(/\s*$/, '\n\n');
  fs.writeFileSync(path, normalized + block);
  console.log('Registered repo-mcp in ' + path);
}

function registerClaude(path, bin) {
  fs.mkdirSync(pathMod.dirname(path), { recursive: true });
  let config = {};
  if (fs.existsSync(path)) {
    const raw = fs.readFileSync(path, 'utf8').trim();
    if (raw) {
      config = JSON.parse(raw);
    }
  }

  if (!config.mcpServers || typeof config.mcpServers !== 'object' || Array.isArray(config.mcpServers)) {
    config.mcpServers = {};
  }

  if (config.mcpServers['repo-mcp']) {
    console.log('repo-mcp already registered in ' + path);
    return;
  }

  config.mcpServers['repo-mcp'] = { command: bin, args: [] };
  fs.writeFileSync(path, JSON.stringify(config, null, 2) + '\n');
  console.log('Registered repo-mcp in ' + path);
}

registerCodex('$CODEX_CONFIG', '$BIN');
registerClaude('$CLAUDE_CONFIG', '$BIN');
"

ADDED=0
while true; do
  if [ "$ADDED" -eq 0 ]; then
    printf 'Add a GitHub repo now? [y/N] '
  else
    printf 'Add another GitHub repo? [y/N] '
  fi
  read -r yn
  case "$yn" in
    [Yy]*)
      printf 'GitHub URL: '
      read -r URL
      printf 'Branch (optional, blank = default): '
      read -r BRANCH
      if [ -z "$BRANCH" ]; then
        node "$ROOT/dist/cli-add.js" "$URL" && ADDED=$((ADDED+1)) || echo "add_repo failed"
      else
        node "$ROOT/dist/cli-add.js" "$URL" "$BRANCH" && ADDED=$((ADDED+1)) || echo "add_repo failed"
      fi
      ;;
    *) break ;;
  esac
done

echo ""
echo "Installed to $ROOT"
echo "Entry:      $BIN"
echo "Registry:   $ROOT/registry.json"
echo "Clients:    $CODEX_CONFIG, $CLAUDE_CONFIG"
echo "Re-run install.sh to add more repos, or call add_repo from Codex or Claude."
echo "Uninstall:  $SRC_DIR/uninstall.sh"
