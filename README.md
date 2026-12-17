# Reusable LLM devcontainer (Git submodule)

A shared devcontainer for running Claude Code, Codex, and Google Antigravity (`agy`) against a project in `/workspace`, isolated from the host machine.

Add it as the `.devcontainer` submodule of any Git repository. Its root contains `devcontainer.json` (not `.devcontainer/devcontainer.json`).

What it includes:

- Claude Code, Codex, and Antigravity (`agy`), plus GitHub CLI (`gh`) and terminal tools (`rg`, `fd`, `bat`, `fzf`, `tree`, `jq`).
- Go toolchain (`gofmt`, `go vet`, `go test`, coverage), `golangci-lint`, and Playwright with Chromium for testing web pages.
- Node.js 22 base runtime (required by the npm-installed CLIs and Playwright).
- Default-deny outbound firewall, non-root `node` user, restricted `sudo`, and `bubblewrap` support.
- Named Docker volumes for CLI logins, Git config, shell history, VS Code extensions, and the Go cache.

## 1. Set up a project

On Windows, use WSL2 Ubuntu, keep repositories in your WSL home (such as `~/projects`, not `/mnt/c/...`), and open them with `code .` from WSL2.

**New project**

```bash
mkdir my-project && cd my-project
git init
git submodule add https://github.com/YOUR_USERNAME/llm-devcontainer.git .devcontainer
code .
```

**Existing project without a devcontainer**

```bash
git clone https://github.com/OWNER/PROJECT.git
cd PROJECT
git submodule add https://github.com/YOUR_USERNAME/llm-devcontainer.git .devcontainer
code .
```

**Existing project that already contains this submodule**

```bash
git clone --recurse-submodules https://github.com/OWNER/PROJECT.git
cd PROJECT
code .
```

If you cloned without `--recurse-submodules`, run `git submodule update --init --recursive`.

Then run **Dev Containers: Reopen in Container** in VS Code.

## 2. Log in once (inside the container)

```bash
gh auth login --hostname github.com --git-protocol https --web
gh auth setup-git
claude
codex login
agy login --no-browser
```

Logins persist in named Docker volumes. No SSH keys, SSH-agent forwarding, or host credential mounts are used. Use HTTPS Git remotes (especially for the submodule URL).

## 3. Persistent Docker volumes

| Volume | Container path | Purpose |
| --- | --- | --- |
| `llm-claude-config` | `/home/node/.claude` | Claude Code config and auth |
| `llm-codex-config` | `/home/node/.codex` | Codex config and auth |
| `llm-gemini-config` | `/home/node/.gemini` | Antigravity (`agy`) config and auth |
| `llm-github-cli-config` | `/home/node/.config/gh` | GitHub CLI auth |
| `llm-git-config` | `/home/node/.config/git` | Git config and credential helper |
| `llm-bash-history` | `/commandhistory` | Persistent Bash history |
| `llm-vscode-extensions` | `/home/node/.vscode-server/extensions` | VS Code extensions |
| `llm-go-cache` | `/home/node/go` | Go module cache and binaries (`GOPATH`) |

`llm-gemini-config` keeps its original name so existing logins survive rebuilds; `agy` stores its state under `/home/node/.gemini/antigravity-cli` and `/home/node/.gemini/config`.

`fix-volume-perms.sh` fixes volume ownership on startup only when a mount point is not owned by `node:node`. Do not remove the volumes when rebuilding.

Tool versions can be pinned through `build.args` in `devcontainer.json`: `CLAUDE_CODE_VERSION`, `CODEX_VERSION`, `GO_VERSION`, `GOLANGCI_LINT_VERSION` (use a `v` prefix, such as `v2.16.0`), and `PLAYWRIGHT_VERSION`. The official `agy` installer always fetches the latest release (it has no version flag), so rebuild with `--no-cache` to update `agy`.

## 4. Updates

In your project:

```bash
git -C .devcontainer fetch origin
git -C .devcontainer switch main
git -C .devcontainer pull --ff-only
git add .devcontainer
git commit -m 'Update devcontainer submodule'
```

Rebuild the container after changing its image or configuration. Concurrent containers share the named volumes above, so simultaneous writes to CLI config or credentials can conflict.

**Upgrading from an older version with bundled skills.** Previous versions installed workflow skills (including `/delegate`) into the CLI volumes. Removing `install-skills.sh` leaves those files behind. Run this once inside the container to remove only the skills previously installed by this repo (hand-added skills stay intact):

```bash
for d in "$CLAUDE_CONFIG_DIR/skills" "$CODEX_HOME/skills" "$HOME/.gemini/skills" "$HOME/.gemini/config/skills"; do
  [ -f "$d/.llm-devcontainer-skills" ] || continue
  while IFS= read -r s; do [ -n "$s" ] && rm -rf -- "$d/$s"; done < "$d/.llm-devcontainer-skills"
  rm -f -- "$d/.llm-devcontainer-skills"
done
```

## 5. Security and isolation

- **Default-deny firewall.** `init-firewall.sh` runs as root on every start. It allows only loopback, the Docker host `/24`, the IPv4 DNS resolvers listed in `/etc/resolv.conf`, GitHub's published IP ranges, and the hostnames in `images/allowed-domains.txt`. IPv6 is blocked. If the script aborts mid-run, its exit trap applies default-deny rules (keeping loopback and the host network) instead of leaving traffic open.
- **Rotating IPs.** Hostnames resolve once when the firewall runs. If an allowlisted host fails with `no route to host` after a long session (such as `proxy.golang.org`), run `sudo /usr/local/bin/init-firewall.sh` to re-resolve the list.
- **Restricted sudo.** `node` may run only `/usr/local/bin/init-firewall.sh` and `/usr/local/bin/fix-volume-perms.sh` without a password. There is no general root access. To add a system package, edit `images/Dockerfile` and rebuild.
- **Capabilities and seccomp.** `runArgs` adds `NET_ADMIN` and `NET_RAW` (only for the firewall script) and passes `seccomp-userns.json`. That profile is Docker's default plus the eight syscalls `bubblewrap` needs for unprivileged user namespaces, allowing agent CLIs to sandbox commands without adding capabilities. The trade-off is exposing user namespaces inside the container.
- **No host credential mounts.** Only the project folder is bind-mounted at `/workspace`.

## 6. Tools

- **Go:** `go` (version from `GO_VERSION`), `gofmt`, `go vet`, `go test -race -coverprofile=coverage.out ./...`, `go tool cover -html=coverage.out`, and `golangci-lint` (bundles `staticcheck`, `errcheck`, and other linters). Cross-compile pure-Go binaries with `GOOS=windows|linux|darwin GOARCH=amd64|arm64 go build`.
- **Web testing:** Playwright with Chromium installed in `/opt/ms-playwright` (`NODE_PATH=/usr/local/lib/node_modules`).
- **Terminal tools:** `rg`, `fd`, `bat`, `fzf`, `tree`, `jq`. Interactive Bash aliases `grep` to `rg`, `find` to `fd`, and `cat` to `bat --paging=never`. Use `command grep`, `command find`, and `command cat` for the originals. Scripts do not load these aliases.

## 7. Working guidelines (optional)

Optional, situational guidelines for planning, building, debugging, and verifying work live in [GUIDELINES.md](GUIDELINES.md). There is no mandatory pipeline; reference it in a prompt or add `Read .devcontainer/GUIDELINES.md` to a project's `AGENTS.md`, `CLAUDE.md`, or `GEMINI.md` when you want it.

## 8. Working on this devcontainer

Conventions, security rules, and validation commands are in [AGENTS.md](AGENTS.md) (`CLAUDE.md` and `GEMINI.md` point there).
