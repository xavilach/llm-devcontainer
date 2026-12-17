#!/bin/bash
# Re-own named-volume mount points to the node user when needed (run via sudo from postStartCommand).
set -euo pipefail

dirs=(
    /home/node/.claude
    /home/node/.codex
    /home/node/.gemini
    /home/node/.config
    /home/node/.config/gh
    /home/node/.config/git
    /home/node/.vscode-server
    /home/node/.vscode-server/extensions
    /home/node/go
    /commandhistory
)

for dir in "${dirs[@]}"; do
    if [[ -d "$dir" && "$(stat -c '%U:%G' "$dir")" != "node:node" ]]; then
        chown -R node:node "$dir"
    fi
done
