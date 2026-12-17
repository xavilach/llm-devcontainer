# AGENTS.md

This repository is a shared devcontainer consumed as the `.devcontainer` Git submodule of multiple projects. Keep changes small, deliberate, and documented.

## Layout

| Path | Role |
| --- | --- |
| `devcontainer.json` | Container config: build args, mounts, capabilities, seccomp profile, VS Code extensions, and `postStartCommand`. Must stay at the repo root. |
| `seccomp-userns.json` | Docker's default seccomp profile (moby v28.0.0) plus eight syscalls so `bubblewrap` can create user namespaces without `CAP_SYS_ADMIN`. |
| `images/Dockerfile` | Container image with numbered, commented, one-concern-per-step layers. |
| `images/init-firewall.sh` | Default-deny outbound firewall, run as root on every start. |
| `images/allowed-domains.txt` | Hostnames the firewall allows. Copied to `/etc/firewall-allowed-domains.txt`. |
| `images/fix-volume-perms.sh` | Re-owns named-volume mount points to `node:node` when needed, run as root on every start. |
| `README.md` | Human-facing setup, volumes, security notes, and tool list. |
| `GUIDELINES.md` | Optional, situational working guidelines projects can reference in their own instructions or prompts. |
| `AGENTS.md` | This file (`CLAUDE.md` and `GEMINI.md` point here). |

## Conventions

1. **Keep Dockerfile steps separate and documented.** Do not merge `apt-get` layers. Every step has a `# NN — Purpose.` comment.
2. **Keep step numbers sequential.** When adding or removing a step, renumber the following steps and verify with `grep -n '^# [0-9][0-9] —' images/Dockerfile`.
3. **Order for cache efficiency.** Put stable layers first (base, apt packages, sudoers, env, dirs, aliases), toolchains next (Go, `golangci-lint`, Playwright), CLIs next, and `COPY` of scripts and `allowed-domains.txt` right before `USER node`.
4. **Single source for persistent env vars.** Keep `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GH_CONFIG_DIR`, `GIT_CONFIG_GLOBAL`, and `HISTFILE` only in the Dockerfile `ENV`. Keep `containerEnv` for runtime flags (`DEVCONTAINER`).
5. **Pin through build args.** Add `ARG X_VERSION` and a matching `build.args` entry in `devcontainer.json` for tools whose installer supports pinning.
6. **Update docs with code.** Any change to volumes, tools, or security behavior updates `README.md` (and this file if conventions change) in the same commit.

## Security model

Do not weaken any of these without the owner's explicit approval:

- **Restricted sudo.** `node` may run only `init-firewall.sh` and `fix-volume-perms.sh` via `/etc/sudoers.d/node`. Never add `NOPASSWD:ALL`, never add a script that accepts arbitrary arguments, and keep both scripts root-owned and not writable by `node`.
- **Default-deny firewall.** Outbound traffic is limited to loopback, the Docker host `/24`, the IPv4 nameservers in `/etc/resolv.conf`, GitHub ranges, and `allowed-domains.txt`. IPv6 is blocked. Keep `set -euo pipefail`, the fail-closed `EXIT` trap, idempotency on re-run (including flushing `ip6tables`), and the end-of-script verification.
- **Seccomp profile.** `seccomp-userns.json` removes `clone` from the two argument-restricted rules in moby's default profile and appends one `SCMP_ACT_ALLOW` rule for `clone`, `unshare`, `setns`, `mount`, `umount`, `umount2`, `pivot_root`, and `sethostname`. Never use `seccomp=unconfined`.
- **Capabilities.** Keep `NET_ADMIN` and `NET_RAW` only for the firewall. Do not add other capabilities or `--privileged`.
- **No host credential mounts.** Store auth in named Docker volumes (`llm-*`). Do not mount SSH keys, the Docker socket, or host home directories.
- **No secrets in git.** Never commit tokens, keys, or personal config.

## Persistent state

Named volumes hold CLI auth, Git config, Bash history, VS Code extensions, and the Go cache (see `README.md` section 3). Never rename a volume without a migration note; renaming logs users out. Adding a volume requires updating four places: `devcontainer.json` mounts, the Dockerfile directory step, `fix-volume-perms.sh`, and the `README.md` volume table.

## Validating changes

No Docker socket is mounted inside the container. Run static checks here and state clearly what could not be verified:

```bash
python3 -c "import json; json.load(open('devcontainer.json')); json.load(open('seccomp-userns.json'))"
for f in images/*.sh; do bash -n "$f"; done
grep -n '^# [0-9][0-9] —' images/Dockerfile
```

Full verification happens on the host after **Dev Containers: Rebuild Container**:

```bash
sudo -n -l                                  # only the two scripts should be listed
curl -sS --max-time 5 https://example.com   # must fail
curl -sS https://api.github.com/zen         # must succeed
claude --version && codex --version && agy --version && gh --version
go version && golangci-lint --version
node -e "require('playwright')"
sudo /usr/local/bin/init-firewall.sh        # re-run to confirm idempotency
bwrap --ro-bind / / --unshare-user --unshare-pid true && echo sandbox-ok
grep Seccomp: /proc/self/status             # 2 means the seccomp filter is active
```

Never report a change as working end to end if only static checks ran.

## Submodule workflow

This repo is checked out inside a parent project at `.devcontainer/`. Commit and push inside this repo first, then update the submodule pointer in the parent project (`git add .devcontainer`). Do not commit on behalf of the owner unless asked. Never force-push, and never change the parent project's files as part of a devcontainer change.
