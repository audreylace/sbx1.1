# sbx — the opencode sandbox

A tiny, dependency-free toolkit for running [opencode](https://opencode.ai) inside a
Docker sandbox: a persistent dev box per project folder, with your project live-mounted
at `/workspace` and everything you install/configure persisted on a named volume.

## The model

- **One container per project folder.** `sbx` named after the folder's basename; run it
  from a parent folder to mount several trees under one container.
- **Persistence lives in the volume, not the container.** `/home/agent` is the
  `agent-home` named volume — opencode, caches, config, and sessions survive `sbx down`,
  container removal, and image rebuilds. Everything else (apt installs, `/usr/local`,
  `/tmp`) is ephemeral.
- **The image is a base, not a bundle.** opencode itself is *not* baked in; you install
  it once inside the sandbox with `sbx-install`, and it lands on the home volume.
- **First-startup seeding.** `sbx-init` (the container CMD) copies canonical configs
  from the image (`/etc/sbx/`) into the home volume only if they don't exist yet, so
  your edits win and survive restarts.

## Files

| File              | What it is                                                          |
|-------------------|-------------------------------------------------------------------------|
| `sbx`             | Up/down runner: starts the container for the current folder, maps ports |
| `build.sh`        | Builds the `opencodesbx:1.1` image; renders secrets into the config     |
| `Dockerfile`      | The sandbox image definition (tools, PATH, canonical config copies)     |
| `sbx-init`        | Container CMD: keeps the box alive, seeds first-startup configs          |
| `sbx-install`     | Installs/updates opencode (v2) into `~/.opencode/bin` on the volume     |
| `opencode.json`   | LLM provider config **template** (`__OPENCODE_API_KEY__` placeholder)   |
| `opencode.key`    | Your API key — gitignored, never committed; spliced in at build time    |
| `sandbox-setup.md`| The agent-facing instructions seeded as `AGENTS.md`                      |

## Secrets

The API key lives in `opencode.key` (one line, gitignored via `.gitignore` and
excluded from the build context via `.dockerignore`). `build.sh` renders
`opencode.json` + `opencode.key` → `opencode.local.json` (also gitignored) with
Python, and that rendered file is what gets baked into the image. The repo only
ever contains the template.

## Usage

```sh
# 1. build the image once
./build.sh

# 2. from any project folder, bring up its sandbox
cd my-project && sbx

# get a shell inside
docker exec -it my-project bash

# 3. inside the sandbox, install opencode once per volume
sbx-install            # or: sbx-install --update to refresh
```

Port mappings: `sbx 8080` maps container port 4096 to host 8080; explicit
`<container>:<host>` pairs work too (`sbx 4096:8080 5173:5173`). Override the image
with `SBX_IMAGE=...`. Tear down with `sbx down` — volumes persist.

## License

MIT — see [LICENSE](LICENSE).
