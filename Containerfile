FROM node:22-bookworm-slim AS node

FROM python:3.12-bookworm

ARG CODEX_VERSION=0.142.5

COPY --from=node /usr/local /usr/local

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        bubblewrap \
        ca-certificates \
        curl \
        git \
        less \
        nano \
        openssh-client \
        poppler-utils \
        ripgrep \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g @openai/codex@${CODEX_VERSION}

RUN mkdir -p /home/codex/.codex && chmod -R 0777 /home/codex

WORKDIR /workspace

ENV HOME=/home/codex
ENV CODEX_HOME=/home/codex/.codex

CMD ["codex"]
