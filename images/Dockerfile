# syntax=docker/dockerfile:1

# 01 — Runtime foundation: Node.js on Debian Bookworm (required by the npm-installed agent CLIs and Playwright).
FROM node:22-bookworm

# 02 — Core build and development dependencies.
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git build-essential python3 \
    jq less sudo && rm -rf /var/lib/apt/lists/*

# 03 — ripgrep (rg): fast recursive content search; interactive replacement for grep.
RUN apt-get update && apt-get install -y --no-install-recommends ripgrep \
    && rm -rf /var/lib/apt/lists/*

# 04 — fd: fast file-name search; interactive alternative to find.
# Debian Bookworm packages this binary as `fdfind`.
RUN apt-get update && apt-get install -y --no-install-recommends fd-find \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && rm -rf /var/lib/apt/lists/*

# 05 — bat: syntax-highlighted file viewing; interactive alternative to cat.
# Debian Bookworm packages this binary as `batcat`.
RUN apt-get update && apt-get install -y --no-install-recommends bat \
    && ln -s /usr/bin/batcat /usr/local/bin/bat \
    && rm -rf /var/lib/apt/lists/*

# 06 — fzf: fuzzy selection in the terminal.
RUN apt-get update && apt-get install -y --no-install-recommends fzf \
    && rm -rf /var/lib/apt/lists/*

# 07 — tree: structured directory listing.
RUN apt-get update && apt-get install -y --no-install-recommends tree \
    && rm -rf /var/lib/apt/lists/*

# 08 — GitHub CLI for HTTPS Git auth, issues, pull requests, and repo operations.
RUN apt-get update && apt-get install -y --no-install-recommends gh \
    && rm -rf /var/lib/apt/lists/*

# 09 — Firewall tooling: iptables/ipset enforce the outbound allowlist, dig resolves it.
RUN apt-get update && apt-get install -y --no-install-recommends \
    iptables ipset dnsutils iproute2 \
    && rm -rf /var/lib/apt/lists/*

# 10 — bubblewrap (bwrap): unprivileged sandbox that agent CLIs can use to confine commands.
# It needs user namespaces, which the seccomp profile in devcontainer.json allows.
RUN apt-get update && apt-get install -y --no-install-recommends bubblewrap \
    && rm -rf /var/lib/apt/lists/*

# 11 — Restricted sudo: `node` may run ONLY these two root-owned scripts, without a password.
# There is no general root access, so an agent cannot lift the firewall or edit system files.
# Need a new system package? Add it to the Dockerfile and rebuild.
RUN printf '%s\n' \
    'node ALL=(root) NOPASSWD: /usr/local/bin/init-firewall.sh, /usr/local/bin/fix-volume-perms.sh' \
    > /etc/sudoers.d/node \
    && chmod 0440 /etc/sudoers.d/node

# 12 — Persistent CLI locations (matched by mounts in devcontainer.json).
# This is the single source for these variables; devcontainer.json does not repeat them.
ENV CLAUDE_CONFIG_DIR=/home/node/.claude \
    CODEX_HOME=/home/node/.codex \
    GH_CONFIG_DIR=/home/node/.config/gh \
    GIT_CONFIG_GLOBAL=/home/node/.config/git/config \
    HISTFILE=/commandhistory/.bash_history

# 13 — Prepare directories; named volume mounts may hide these at runtime.
# /commandhistory holds persistent Bash history. /home/node/.gemini holds Antigravity config/auth.
RUN mkdir -p /home/node/.claude /home/node/.codex /home/node/.gemini \
    /home/node/.config/gh /home/node/.config/git \
    /home/node/.vscode-server/extensions /home/node/go /commandhistory /workspace \
    && touch /commandhistory/.bash_history \
    && chown -R node:node /home/node/.claude /home/node/.codex \
       /home/node/.gemini /home/node/.config /home/node/.vscode-server \
       /home/node/go /commandhistory /workspace

# 14 — Opt-in modern interactive command aliases (never affect scripts).
# Use `command grep`, `command find`, and `command cat` to bypass aliases.
# Append history after each command so concurrent shells do not lose entries.
RUN printf '%s\n' \
    '# Modern interactive tools — Bash only' \
    "alias grep='rg'" \
    "alias find='fd'" \
    "alias cat='bat --paging=never'" \
    "alias rgi='rg --hidden --glob !.git'" \
    > /etc/profile.d/modern-cli.sh \
    && printf '%s\n' \
    'if [ -f /etc/profile.d/modern-cli.sh ]; then' \
    '  . /etc/profile.d/modern-cli.sh' \
    'fi' \
    'PROMPT_COMMAND="${PROMPT_COMMAND%"${PROMPT_COMMAND##*[![:space:];]}"}"' \
    'PROMPT_COMMAND="${PROMPT_COMMAND:+$PROMPT_COMMAND; }history -a"' >> /home/node/.bashrc

# 15 — Go toolchain from go.dev (official tarball for the build architecture).
# Downloaded to disk first so curl failures are not masked by /bin/sh lacking pipefail.
# GOPATH is /home/node/go, a named volume, so the module cache survives rebuilds.
ARG GO_VERSION=1.27.3
RUN arch="$(dpkg --print-architecture)" \
    && curl -fsSL -o /tmp/go.tar.gz "https://go.dev/dl/go${GO_VERSION}.linux-${arch}.tar.gz" \
    && tar -C /usr/local -xzf /tmp/go.tar.gz \
    && rm -f /tmp/go.tar.gz
ENV GOROOT=/usr/local/go \
    GOPATH=/home/node/go \
    PATH=/usr/local/go/bin:/home/node/go/bin:${PATH}

# 16 — golangci-lint: Go meta-linter (bundles staticcheck, govet, errcheck, and others).
# The official installer verifies the binary checksum against the release manifest.
# Pin with a `v`-prefixed tag (for example `v2.16.0`), or leave as `latest`.
ARG GOLANGCI_LINT_VERSION=latest
RUN curl -fsSL -o /tmp/golangci-lint-install.sh https://golangci-lint.run/install.sh \
    && if [ "${GOLANGCI_LINT_VERSION}" = "latest" ]; then \
         sh /tmp/golangci-lint-install.sh -b /usr/local/bin; \
       else \
         sh /tmp/golangci-lint-install.sh -b /usr/local/bin "${GOLANGCI_LINT_VERSION}"; \
       fi \
    && rm -f /tmp/golangci-lint-install.sh

# 17 — Playwright with Chromium for testing web apps and pages.
# Browsers live in /opt/ms-playwright; system libraries are installed at build time so no
# firewall entry is needed at runtime. NODE_PATH lets scripts `require('playwright')`.
ARG PLAYWRIGHT_VERSION=latest
ENV PLAYWRIGHT_BROWSERS_PATH=/opt/ms-playwright \
    NODE_PATH=/usr/local/lib/node_modules
RUN --mount=type=cache,target=/root/.npm \
    npm install --global playwright@${PLAYWRIGHT_VERSION} \
    && playwright install --with-deps chromium \
    && chmod -R a+rX /opt/ms-playwright \
    && rm -rf /var/lib/apt/lists/*

# CLI versions: override via "build.args" in devcontainer.json to pin (default: latest).
# Placed after toolchains because they change more often, keeping earlier layers cached.
ARG CLAUDE_CODE_VERSION=latest
ARG CODEX_VERSION=latest

# 18 — Claude Code CLI (npm download cache kept across builds).
RUN --mount=type=cache,target=/root/.npm \
    npm install --global @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}

# 19 — OpenAI Codex CLI.
RUN --mount=type=cache,target=/root/.npm \
    npm install --global @openai/codex@${CODEX_VERSION}

# 20 — Google Antigravity CLI (`agy`).
# The official installer always fetches the latest release (it has no version flag); rebuild
# with --no-cache to update. Auto-updates are disabled so the image stays immutable.
ENV AGY_CLI_DISABLE_AUTO_UPDATE=true
RUN curl -fsSL -o /tmp/agy-install.sh https://antigravity.google/cli/install.sh \
    && bash /tmp/agy-install.sh --dir /usr/local/bin \
    && rm -f /tmp/agy-install.sh \
    && chmod 0755 /usr/local/bin/agy

# 21 — Root-owned helper scripts and the outbound domain allowlist.
# Placed last before USER node so editing scripts or allowed-domains.txt does not rebuild
# Go, Playwright, or the agent CLIs.
COPY images/init-firewall.sh images/fix-volume-perms.sh /usr/local/bin/
COPY images/allowed-domains.txt /etc/firewall-allowed-domains.txt
RUN chmod 0755 /usr/local/bin/init-firewall.sh /usr/local/bin/fix-volume-perms.sh \
    && chmod 0644 /etc/firewall-allowed-domains.txt

# 22 — Drop privileges and set the working directory.
USER node
WORKDIR /workspace
CMD ["sleep", "infinity"]
