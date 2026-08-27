# Build: docker build $(sed 's/^/--build-arg /' versions.env) -t pi:0.84.1 .
ARG NODE_MAJOR=24
FROM node:${NODE_MAJOR}-bookworm-slim

ARG PI_VERSION=0.84.1
ARG INSTALL_CLAUDE_CODE=1

RUN apt-get update && apt-get install -y --no-install-recommends \
      bash ca-certificates git ripgrep fd-find jq \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}"

RUN if [ "${INSTALL_CLAUDE_CODE}" = "1" ]; then \
      npm install -g @anthropic-ai/claude-code; \
    fi

COPY config/settings.json      /root/.pi/agent/settings.json
COPY config/SYSTEM.md          /root/.pi/agent/SYSTEM.md
COPY config/web-search.json    /root/.pi/web-search.json
COPY config/auth.json          /root/.pi/agent/auth.json
COPY config/extensions/        /root/.pi/agent/extensions/
COPY config/skills/            /root/.agents/skills/
COPY config/permissions.json   /root/.pi/agent/permissions.json
COPY config/claude-bridge.json /tmp/claude-bridge.json
RUN sed "s|__CLAUDE_BIN__|$(command -v claude 2>/dev/null || true)|" /tmp/claude-bridge.json \
      > /root/.pi/agent/claude-bridge.json && rm /tmp/claude-bridge.json

# Install the pinned pi-subagents up front, then apply local patches to it. The
# pin keeps `pi update` from replacing the patched tree with an unpatched release.
COPY scripts/patch-packages.sh /usr/local/bin/pi-patch-packages
RUN chmod 755 /usr/local/bin/pi-patch-packages \
    && pi install -na "$(jq -r '.packages[] | select(startswith("npm:pi-subagents"))' /root/.pi/agent/settings.json)" \
    && pi-patch-packages /root/.pi/agent/npm/node_modules

WORKDIR /workspace
ENTRYPOINT ["pi"]
