## Usage notes

- Version 3 switches `t3code` to upstream `pingdotgg/t3code` native Linux GitHub release tarballs via mise (`github:pingdotgg/t3code`) and removes the `node:1` dependency. Compose with this repository's `node` feature separately if your container needs Node.js or npm.
- `version` defaults to `latest`; explicit pins (with or without a leading `v`) remain supported for releases publishing standalone Linux tarballs (`0.0.42` and later).
- Commands resolve through mise shims. Trusted workspace `mise.toml` files can override the image's default version with `t3 = "<version>"` under `[tools]`; run `mise install` as the container running user to install missing versions.
- The system alias in `/etc/mise/conf.d/t3code.toml` pins `t3` to `github:pingdotgg/t3code` for the container architecture so both image builds and workspace overrides stay native and Node-free.
- The feature installs `libatomic`, `libgcc`, and `libstdc++` for T3 Code's prebuilt Linux binary, `curl` for startup readiness checks, and the Wolfi runtime libraries and fonts (`fontconfig`, `font-liberation`, `mesa-gbm`, and X11/ATK/NSS/ALSA libraries) required by T3's built-in `chrome-headless-shell` browser. It does not install Node.js, npm, Python, or a compiler toolchain.
- `autoStart=false` only installs the CLI and startup hook. Set `autoStart=true` or runtime `T3CODE_AUTO_START=true` to start the server at container startup.
- Persist `baseDir` with a host bind mount. It contains T3 settings, pairing/session state, provider settings, logs, and may contain secrets.
- `workspaceDir` should be a path inside the DevPod workspace container. If empty, the post-start working directory is used.
- For mobile access, compose this feature with the `tailscale` feature and expose `http://127.0.0.1:3773` through Tailscale Serve.

Example DevPod overlay:

```json
{
    "features": {
        "ghcr.io/davzucky/devcontainers-features-wolfi/t3code:3": {
            "autoStart": true,
            "baseDir": "/persist/devpod-t3/t3",
            "host": "127.0.0.1",
            "port": "3773"
        }
    }
}
```
