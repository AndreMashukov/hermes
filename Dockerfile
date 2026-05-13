FROM --platform=linux/amd64 nousresearch/hermes-agent:latest

# Install git and python-telegram-bot into Hermes' own venv
RUN apt-get update -qq && apt-get install -y --no-install-recommends git \
    && rm -rf /var/lib/apt/lists/* \
    && uv pip install --python /opt/hermes/.venv python-telegram-bot

# Java and Node installed at runtime into /opt/data — expose them in PATH
ENV JAVA_HOME=/opt/data/java/jdk-21.0.10+7
ENV NODE_HOME=/opt/data/node/node-v22.15.0-linux-x64
ENV PATH="${JAVA_HOME}/bin:${NODE_HOME}/bin:${PATH}"

# NX: disable daemon and TUI so it runs cleanly without a PTY
ENV NX_DAEMON=false
ENV NX_TUI=false
ENV NX_TASKS_RUNNER_DYNAMIC_OUTPUT=false
ENV NX_CACHE_DIRECTORY=/opt/data/.nx/cache
ENV NX_WORKSPACE_DATA_DIRECTORY=/opt/data/.nx/workspace-data

# Point HOME to writable volume so shells, npm, yarn configs work
ENV HOME=/opt/data

# Default model provider (override at runtime with -e)
ENV HERMES_MODEL_PROVIDER=glm

USER root

CMD ["hermes"]
