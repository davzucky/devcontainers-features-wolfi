
# antigravity (antigravity)

Installs Google Antigravity CLI through mise on Wolfi base images.

## Example Usage

```json
"features": {
    "ghcr.io/davzucky/devcontainers-features-wolfi/antigravity:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| version | Select the Antigravity CLI version to install. | string | latest |

## Usage notes

- The system alias pins `antigravity-cli` and `agy` to mise's `aqua:google-antigravity/antigravity-cli` backend for image and workspace installs. It downloads native binaries and requires no Node.js or npm.
- Exposes both `agy` and `antigravity` commands through mise shims.
- Sets `AGY_CLI_DISABLE_AUTO_UPDATE=true` in `containerEnv` so mise-managed versions are not silently overwritten by the CLI's built-in auto-updater.
- `version` defaults to `latest`. Explicit release versions, with or without a leading `v`, are supported.
- The image records a shared default in `/etc/mise/conf.d/antigravity.toml`. Trusted workspace `mise.toml` files can override it with `antigravity-cli = "<version>"` (or `agy = "<version>"`) under `[tools]`. Run `mise install` as the container running user to install missing versions.
- Run `agy` inside the container to sign in, following the [official Antigravity CLI repository](https://github.com/google-antigravity/antigravity-cli).
- Installs bash, Git, and ripgrep through apk.


---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/davzucky/devcontainers-features-wolfi/blob/main/src/antigravity/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
