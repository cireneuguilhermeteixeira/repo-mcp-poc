#!/usr/bin/env bash
set -euo pipefail

ROOT="$HOME/.mcp/repo-tool"
CODEX_CONFIG="$HOME/.codex/config.toml"
CLAUDE_CONFIG="$HOME/.claude.json"

if [ -d "$ROOT" ]; then
  rm -rf "$ROOT"
  echo "Removed $ROOT"
fi

node -e "
    const fs = require('fs');

    function unregisterCodex(p) {
      if (!fs.existsSync(p)) return;
      const marker = '[mcp_servers.repo-mcp]';
      const content = fs.readFileSync(p, 'utf8');
      const lines = content.split(/\r?\n/);
      const out = [];
      let skipping = false;

      for (const line of lines) {
        if (!skipping && line.trim() === marker) {
          skipping = true;
          continue;
        }
        if (skipping && /^\s*\[/.test(line)) {
          skipping = false;
        }
        if (!skipping) {
          out.push(line);
        }
      }

      const next = out.join('\n').replace(/\n{3,}/g, '\n\n').replace(/^\s+/, '');
      if (next !== content) {
        fs.writeFileSync(p, next.replace(/\s*$/, '\n'));
        console.log('Unregistered repo-mcp from ' + p);
      }
    }

    function unregisterClaude(p) {
      if (!fs.existsSync(p)) return;
      const raw = fs.readFileSync(p, 'utf8').trim();
      if (!raw) return;
      const config = JSON.parse(raw);
      if (!config.mcpServers || typeof config.mcpServers !== 'object') return;
      if (!config.mcpServers['repo-mcp']) return;
      delete config.mcpServers['repo-mcp'];
      fs.writeFileSync(p, JSON.stringify(config, null, 2) + '\n');
      console.log('Unregistered repo-mcp from ' + p);
    }

    unregisterCodex('$CODEX_CONFIG');
    unregisterClaude('$CLAUDE_CONFIG');
"
