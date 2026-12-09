# opencode sandbox — reusable base image.
#
# Model: the container is a persistent dev box, not an app server. The CMD
# just keeps it alive; you get a shell with `docker exec -it <name> bash`
# (the host-side `sbx` launcher does the docker run for you).
#
# Persistence: everything under /home/agent lives on ONE named volume
# (agent-home) and survives container removal and image rebuilds. The image
# stays a clean base; project identity (repos, state) lives in the mounts.
# See sandbox-setup.md (injected into every session as global AGENTS.md).
#
# Base: mcr.microsoft.com/dotnet/sdk:11.0 (Ubuntu 26.04 + .NET 11 SDK:
# compiler, dotnet build/publish/test/run), plus node 24 LTS + yarn (via
# corepack) + build essentials.
#
# opencode itself is NOT baked in: run `sbx-install` inside the container
# once — it lands in ~/.opencode/bin (home volume → persists, updatable).
#
# Build args:
#   NODE_VERSION  — node release to bake in (default: current 24.x LTS)
#   USER_UID / USER_GID — match your host user so bind-mounted repos are
#   writable. On Docker Desktop for Mac this is cosmetic; on a Linux host
#   pass `id -u` / `id -g`.

FROM mcr.microsoft.com/dotnet/sdk:11.0

ARG USERNAME=agent
ARG USER_UID=5000
ARG USER_GID=5000
ARG NODE_VERSION=24.23.0

ENV DEBIAN_FRONTEND=noninteractive

# .NET CLI: no telemetry phoning home from the sandbox.
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1

# /home/agent is the persistence boundary (mounted as the agent-home volume).
# npm globals go to ~/.npm-global so they persist too.
ENV HOME=/home/agent
ENV NPM_CONFIG_PREFIX=/home/$USERNAME/.npm-global
# Pointer to the sandbox setup doc (seeded into the home volume on first startup).
ENV SBX_SETUP=/etc/sbx/SETUP.md

# build-essential + python3: node-gyp native module builds.
# git + openssh-client: repos. dumb-init: PID 1 signal handling.
# sudo: passwordless for the sandbox user (system installs stay ephemeral).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential python3 git openssh-client \
        dumb-init curl ca-certificates sudo \
    && rm -rf /var/lib/apt/lists/*

# Passwordless sudo for the sandbox user.
RUN set -eux; \
    echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" >"/etc/sudoers.d/$USERNAME"; \
    chmod 0440 "/etc/sudoers.d/$USERNAME"; \
    grep -qE '^[[:space:]]*[@#]includedir[[:space:]]+/etc/sudoers\.d' /etc/sudoers \
        || printf '@includedir /etc/sudoers.d\n' >>/etc/sudoers

# node (npm/npx/corepack) from the official tarball — distro- and arch-agnostic.
RUN set -eux; \
    case "$(uname -m)" in \
        x86_64) NODE_ARCH=x64 ;; \
        aarch64 | arm64) NODE_ARCH=arm64 ;; \
        *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;; \
    esac; \
    curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${NODE_ARCH}.tar.gz" \
        | tar -xz -C /usr/local --strip-components=1

# corepack shims (yarn/pnpm) go into /usr/local/bin — enable as root,
# before dropping to the agent user.
RUN corepack enable

# Refuse to run as root inside the container; dedicated unprivileged user.
RUN groupadd --gid $USER_GID $USERNAME \
    && useradd --uid $USER_UID --gid $USER_GID --shell /bin/bash --create-home $USERNAME

# Canonical agent-facing files live in /etc/sbx (image side; rebuilt fresh each
# time). sbx-init seeds them into ~/.config/opencode on FIRST startup only —
# it never overwrites, so edits made inside the container persist. To pick up
# image changes later, delete the volume-side copy and restart.
COPY sandbox-setup.md /etc/sbx/SETUP.md
# Rendered by build.sh from the opencode.json template + opencode.key (secret,
# gitignored) — never COPY the template itself.
COPY opencode.local.json /etc/sbx/opencode.json
RUN chown -R $USER_UID:$USER_GID /home/$USERNAME

# Global-bin helpers from the build context:
#   sbx-install — install/update opencode into the home volume
#   sbx-init    — container CMD: seed first-startup files, then keep alive
COPY sbx-install sbx-init /usr/local/bin/
RUN chmod 0755 /usr/local/bin/sbx-install /usr/local/bin/sbx-init

USER $USERNAME

# yarn via corepack, pre-downloaded at build time so `yarn` works immediately
# (and offline). The cache lands in ~/.cache/node/corepack -> home volume.
# Note: rebuilding the image does NOT refresh an existing agent-home volume;
# caches self-heal (re-download on first use).
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN corepack prepare yarn@4.x --activate

# opencode's binary lands in ~/.opencode/bin after `sbx-install`; npm globals
# land in ~/.npm-global/bin. Both are on the home volume — keep them on PATH.
ENV PATH="/home/$USERNAME/.opencode/bin:/home/$USERNAME/.npm-global/bin:${PATH}"

WORKDIR /workspace

# Convention: services you run inside that should be reachable from the host
# listen on 4096 (the launcher maps host port -> container 4096).
EXPOSE 4096

ENTRYPOINT ["/usr/bin/dumb-init", "--"]
# Keep the dev box alive; get in with `docker exec -it <name> bash`.
CMD ["/usr/local/bin/sbx-init"]
