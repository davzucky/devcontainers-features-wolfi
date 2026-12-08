## Usage notes

- Version 3 removes the mandatory `node:1` dependency and keeps Pi Node-free by default. Compose this feature with this repository's `node` feature (with `installNpm: true`) if you install npm-based Pi packages.
- Uses the `mise:1` feature. `version` defaults to `latest`; explicit pins remain supported.
- The system alias in `/etc/mise/conf.d/pi.toml` pins `pi` to mise's native `aqua:earendil-works/pi` backend for image and workspace installs, preventing fallback to `npm:@earendil-works/pi-coding-agent`.
- Commands resolve through mise shims. Trusted workspace `mise.toml` files can override the image's default version; run `mise install` as the container running user to install missing versions.
- The feature bind-mounts `${localEnv:TEMP:/tmp}/pi` to `/tmp/pi-host-tmp`.
- To copy shared cross-harness skills from `~/.agents/skills`, compose this feature with the `agent-skills` feature. `copySkills` only copies Pi-specific skills from `~/.pi/agent/skills`.
- Use the host scripts in `src/pi/host/pi-agent-copy` (POSIX) and `src/pi/host/pi-agent-copy.cmd` (Windows). Call the shared base name `pi-agent-copy` from `initializeCommand` so each OS resolves the right script.
- The host helper stages supported entries from `${PI_CODING_AGENT_DIR}` when set, otherwise from `~/.pi/agent`, into `${TEMP:-/tmp}/pi/agent`. It creates the temp directory and exits successfully with a warning when Pi is not configured on the host.
- The container startup hook copies selected entries into `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}` for the container running user.
- Missing selected entries are skipped with a warning.
- `copyAll` includes all supported files and directories: `settings.json`, `auth.json`, `models.json`, `keybindings.json`, `AGENTS.md`, `SYSTEM.md`, `APPEND_SYSTEM.md`, `prompts/`, `skills/`, `extensions/`, and `themes/`.
- Package directories (`npm/`, `git/`), sessions, logs, caches, and temporary files are intentionally never staged or copied.
- Security: `copyAuth` and `copyAll` copy credentials. `copyExtensions` and `copyAll` copy executable extension code. Use these options only with trusted containers and projects.

Example `initializeCommand` (copy both host scripts into your repo, for example `.devcontainer/`):

```json
"initializeCommand": ".devcontainer/pi-agent-copy"
```
