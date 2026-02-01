FROM mcr.microsoft.com/devcontainers/base:debian

# Nix feature handles all tooling installation.
# This Dockerfile just provides a minimal Debian base.

RUN apt-get update && apt-get install -y \
    curl \
    git \
    inotify-tools \
    && rm -rf /var/lib/apt/lists/*
