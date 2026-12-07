## Usage notes

- Uses mise's native `antigravity-cli` (`aqua:google-antigravity/antigravity-cli`) distribution; Node.js and npm are not required.
- Exposes both `agy` and `antigravity` commands through mise shims.
- `version` defaults to `latest`. Explicit release versions, with or without a leading `v`, are supported.
- The image records a shared default in `/etc/mise/conf.d/antigravity.toml`. Trusted workspace `mise.toml` files can override it with `antigravity-cli = "<version>"` under `[tools]`. Run `mise install` as the container running user to install missing versions.
- Run `agy` inside the container to sign in, following the [official Antigravity CLI repository](https://github.com/google-antigravity/antigravity-cli).
- Installs bash, Git, and ripgrep through apk.
