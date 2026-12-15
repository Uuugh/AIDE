# AIDE dev container: OpenCode + Claude Code + Flutter/Dart + Playwright + git.
# DRAFT. Not built or tested yet (no docker in the authoring session).
# Every version is an ARG so Renovate can bump it and CI can rebuild.
FROM debian:13-slim

# renovate: datasource=npm depName=@opencode/cli
ARG OPENCODE_VERSION=2.5.1
# renovate: datasource=github-tags depName=flutter/flutter
ARG FLUTTER_VERSION=3.50.2
# Flutter is NOT in the image: the entrypoint clones this tag into the sdks volume.
# renovate: datasource=npm depName=@playwright/mcp
ARG PLAYWRIGHT_MCP_VERSION=0.0.87
# renovate: datasource=npm depName=playwright
ARG PLAYWRIGHT_VERSION=1.60.0
# Claude Code comes from the signed apt repo. Empty = newest "stable" build.
ARG CLAUDE_CODE_VERSION=

ENV DEBIAN_FRONTEND=noninteractive \
    PLAYWRIGHT_BROWSERS_PATH=/opt/playwright \
    FLUTTER_HOME=/home/aide/sdks/flutter \
    FLUTTER_VERSION=${FLUTTER_VERSION} \
    USE_BUILTIN_RIPGREP=0

# Base tools. Flutter needs: curl git unzip xz-utils zip libglu1-mesa.
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash ca-certificates curl gnupg git openssh-client \
      nodejs npm python3 python3-pip python3-yaml \
      gosu ripgrep shellcheck unzip xz-utils zip libglu1-mesa \
 && rm -rf /var/lib/apt/lists/*

# Claude Code: official apt repo.
RUN install -d -m 0755 /etc/apt/keyrings \
 && curl -fsSL https://downloads.claude.ai/keys/claude-code.asc -o /etc/apt/keyrings/claude-code.asc \
 && echo "deb [signed-by=/etc/apt/keyrings/claude-code.asc] https://downloads.claude.ai/claude-code/apt/stable stable main" \
      > /etc/apt/sources.list.d/claude-code.list \
 && apt-get update \
 && if [ -n "$CLAUDE_CODE_VERSION" ]; then apt-get install -y claude-code="${CLAUDE_CODE_VERSION}"; \
    else apt-get install -y claude-code; fi \
 && rm -rf /var/lib/apt/lists/*

# OpenCode, pinned.
RUN npm install -g "@opencode/cli@${OPENCODE_VERSION}"


# Playwright + Chromium and its OS libraries. Keep PLAYWRIGHT_VERSION in step with the MCP package.
RUN npm install -g "playwright@${PLAYWRIGHT_VERSION}" "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" \
 && playwright install --with-deps chromium \
 && chmod -R a+rX /opt/playwright

# User aide: uid 1000, gid 100 (group "users" exists in Debian).
# The image starts as root; the entrypoint drops to aide with gosu.
RUN useradd -m -u 1000 -g 100 -s /bin/bash aide \
 && mkdir -p /home/aide/office /home/aide/sdks /home/aide/projects \
 && chown aide:users /home/aide/sdks /home/aide/projects
ENV PATH="${FLUTTER_HOME}/bin:${FLUTTER_HOME}/bin/cache/dart-sdk/bin:${PATH}"

COPY aide-entrypoint.sh /usr/local/bin/aide-entrypoint.sh
RUN chmod 755 /usr/local/bin/aide-entrypoint.sh

WORKDIR /home/aide/projects
EXPOSE 4096
ENTRYPOINT ["/usr/local/bin/aide-entrypoint.sh"]
CMD ["opencode", "serve", "--hostname", "0.0.0.0", "--port", "4096"]
