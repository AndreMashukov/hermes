# Pin upstream base so rebuilds do not layer patches onto the locally tagged image.
# Update the digest after `docker pull nousresearch/hermes-agent:latest` when upgrading.
ARG HERMES_UPSTREAM=nousresearch/hermes-agent@sha256:31bd3fae34548b6b3d52bee0db805188892099fc9b44a8f4c111a24af62c5deb
FROM --platform=linux/amd64 ${HERMES_UPSTREAM}

# Pre-build the dashboard web UI so --skip-build works at runtime.
# Node lives in the data volume (not available at build time), so we
# download a temporary copy just for this step, then remove it.
RUN mkdir -p /tmp/node-build && \
    curl -fsSL https://nodejs.org/dist/v22.15.0/node-v22.15.0-linux-x64.tar.gz \
        | tar -xz -C /tmp/node-build --strip-components=1 && \
    cd /opt/hermes/web && \
    /tmp/node-build/bin/npm ci --prefer-offline && \
    /tmp/node-build/bin/npm run build && \
    rm -rf /tmp/node-build /opt/hermes/web/node_modules

# Install git, python-telegram-bot, OpenVPN, Tailscale, gcloud CLI, and Terraform
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends git openvpn curl ca-certificates gnupg libcap2-bin iptables apt-transport-https && \
    curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
        | gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" \
        > /etc/apt/sources.list.d/google-cloud-sdk.list && \
    curl -fsSL https://apt.releases.hashicorp.com/gpg \
        | gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com bookworm main" \
        > /etc/apt/sources.list.d/hashicorp.list && \
    curl -fsSL https://pkgs.tailscale.com/stable/debian/bookworm.noarmor.gpg \
        | tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null && \
    curl -fsSL https://pkgs.tailscale.com/stable/debian/bookworm.tailscale-keyring.list \
        | tee /etc/apt/sources.list.d/tailscale.list && \
    apt-get update -qq && \
    apt-get install -y -q tailscale google-cloud-cli terraform && \
    gcloud --version && terraform version && \
    setcap cap_net_admin,cap_net_raw+ep /usr/sbin/openvpn && \
    apt-get clean && rm -rf /var/lib/apt/lists/* && \
    uv pip install --python /opt/hermes/.venv python-telegram-bot 'anthropic>=0.39.0'

# Install GitHub Copilot CLI
RUN curl -fsSL https://gh.io/copilot-install | bash

# Cursor Agent CLI (`agent` / `cursor-agent`).
# Install under /opt/cursor — NOT /root/.local, because docker-compose mounts
# a tmpfs on /root/.local at runtime which would hide a default install.
# Symlink into /usr/local/bin so it stays on PATH even when HOME=/opt/data.
RUN mkdir -p /opt/cursor && \
    HOME=/opt/cursor curl -fsSL https://cursor.com/install | HOME=/opt/cursor bash && \
    ln -sfn /opt/cursor/.local/bin/agent /usr/local/bin/agent && \
    ln -sfn /opt/cursor/.local/bin/cursor-agent /usr/local/bin/cursor-agent && \
    agent --version

# Browser automation: Hermes browser_* tools use agent-browser (npm).
# Upstream image ships Chromium under PLAYWRIGHT_BROWSERS_PATH but often
# omits the CLI / language bindings. Bake them in so agent sessions can
# drive a headless browser without a runtime npm/pip install.
ENV PLAYWRIGHT_BROWSERS_PATH=/opt/hermes/.playwright
RUN npm install -g agent-browser@0.26.0 playwright && \
    npx playwright install-deps chromium && \
    uv pip install --python /opt/hermes/.venv playwright && \
    /opt/hermes/.venv/bin/python -m playwright install chromium --only-shell && \
    ln -sf "$(npm root -g)/agent-browser/bin/agent-browser.js" /usr/local/bin/agent-browser && \
    chmod 755 /usr/local/bin/agent-browser && \
    agent-browser --version && \
    playwright --version && \
    /opt/hermes/.venv/bin/python -c "import playwright; print('python-playwright ok')"

# Copy ProtonVPN config
COPY sg-free-19.protonvpn.udp.ovpn /etc/openvpn/sg-free-19.protonvpn.udp.ovpn
COPY start-protonvpn.sh /usr/local/bin/start-protonvpn
RUN chmod 755 /usr/local/bin/start-protonvpn

# Patches for VPN-routed Telegram connect and MCP env passthrough
COPY patches/patch_telegram_setcommands_timeout.py /tmp/patch_telegram_setcommands_timeout.py
COPY patches/patch_mcp_safe_env.py /tmp/patch_mcp_safe_env.py
RUN /opt/hermes/.venv/bin/python /tmp/patch_telegram_setcommands_timeout.py && \
    /opt/hermes/.venv/bin/python /tmp/patch_mcp_safe_env.py && \
    rm /tmp/patch_telegram_setcommands_timeout.py /tmp/patch_mcp_safe_env.py

# Java and Node installed at runtime into /opt/data — expose them in PATH.
# Cursor Agent lives under /opt/cursor (also symlinked into /usr/local/bin).
ENV JAVA_HOME=/opt/data/java/jdk-21.0.10+7
ENV NODE_HOME=/opt/data/node/node-v22.15.0-linux-x64
ENV PATH="/usr/local/bin:/opt/cursor/.local/bin:${JAVA_HOME}/bin:${NODE_HOME}/bin:${PATH}"

# NX: disable daemon and TUI so it runs cleanly without a PTY
ENV NX_DAEMON=false
ENV NX_TUI=false
ENV NX_TASKS_RUNNER_DYNAMIC_OUTPUT=false
ENV NX_CACHE_DIRECTORY=/opt/data/.nx/cache
ENV NX_WORKSPACE_DATA_DIRECTORY=/opt/data/.nx/workspace-data

# Point HOME to writable volume so shells, npm, yarn configs work
ENV HOME=/opt/data

# GCP / Terraform: keep credentials, config, and plugin cache on the writable data volume
ENV CLOUDSDK_CONFIG=/opt/data/.config/gcloud
ENV TF_PLUGIN_CACHE_DIR=/opt/data/.terraform.d/plugin-cache
ENV TF_CLI_CONFIG_FILE=/opt/data/.terraform.d/terraformrc

# Default model provider (override at runtime with -e)
ENV HERMES_MODEL_PROVIDER=minimax

USER root

CMD ["hermes"]
