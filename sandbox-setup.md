# Sandbox setup

You are inside a Docker sandbox container (`opencodesbx`), not on the user's machine.

- `/home/agent` persists across containers and rebuilds (one volume). Everything else — apt installs, `/usr/local`, `/tmp` — is ephemeral.
- `/workspace` is a live bind mount of the user's host folder; edits land on the host.
- sudo is passwordless; apt installs are ephemeral.
- Ports: anything listening on 4096 inside is mapped to the host. Dotnet web apps listen on 8080 (`ASPNETCORE_HTTP_PORTS`) — set it to 4096 to use the mapped port.
- These instructions are `~/.config/opencode/AGENTS.md` — on the persistent home volume, alongside `opencode.json` (LLM providers). Customize freely; edits survive restarts.
- The image-side canonical copy is `/etc/sbx/SETUP.md` (rebuilt fresh on every image build) — read it directly alongside the volume copy; `sbx-init` seeds it into the home volume on first startup only and never overwrites.
