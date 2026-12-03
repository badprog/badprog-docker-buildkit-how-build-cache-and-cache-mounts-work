# syntax=docker/dockerfile:1
# badprog.com

# ============================================================
# BASE : APT
# ============================================================
FROM ubuntu:24.04 AS apt-stage

ARG APT_BUST=1

ENV PATH=/opt/west-venv/bin:${PATH}

RUN rm -f /etc/apt/apt.conf.d/docker-clean \
    && echo 'Binary::apt::APT::Keep-Downloaded-Packages "true";' \
       > /etc/apt/apt.conf.d/keep-cache

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    echo "========== APT - Build with APT_BUST=${APT_BUST} ==========" \
    && mkdir -p /var/cache/apt/archives /var/lib/apt/lists \
    && echo "=== APT - Before - Begin ===" \
    && du -sh /var/cache/apt /var/lib/apt/lists \
    && find /var/cache/apt/archives -name '*.deb' -printf '%f %s bytes\n' \
    && echo "=== APT - Before - End ===" \
    && echo "=== APT - Update - Begin ===" \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    build-essential ca-certificates ccache curl git \
    python3 python3-pip python3-venv \
    && echo "=== APT - Update - End ===" \
    && echo "=== APT - After - Begin ===" \
    && du -sh /var/cache/apt /var/lib/apt/lists \
    && find /var/cache/apt/archives -name '*.deb' -printf '%f %s bytes\n' \
    && echo "=== APT - After - End ==="

# ============================================================
# CCACHE
# ============================================================
FROM apt-stage AS ccache-stage

ARG CCACHE_BUST=1

RUN --mount=type=cache,target=/root/.cache/ccache,sharing=locked \
    echo "========== CCACHE - Build with CCACHE_BUST=${CCACHE_BUST} ==========" \
    && echo "=== CCACHE - Before - Begin ===" \
    && du -sh /root/.cache/ccache \
    && echo "=== CCACHE - Before - End ===" \
    && echo "=== CCACHE - Stats and build - Begin ===" \
    && ccache --show-stats \
    && printf 'int main(void) { return 0; }\n' > /tmp/cache-stage.c \
    && ccache gcc -c /tmp/cache-stage.c -o /tmp/cache-stage.o \
    && echo "=== CCACHE - Stats and build - After ===" \
    && echo "=== CCACHE - After - Begin ===" \
    && du -sh /root/.cache/ccache \
    && ccache --show-stats \
    && echo "=== CCACHE - After - End ==="

# ============================================================
# PIP
# ============================================================
FROM apt-stage AS pip-stage

RUN python3 -m venv /opt/west-venv

ARG PIP_BUST=1

RUN --mount=type=cache,target=/root/.cache/pip,sharing=locked \
    echo "========== PIP - Build with PIP_BUST=${PIP_BUST} ==========" \
    && echo "=== PIP - Before - Begin ===" \
    && du -sh /root/.cache/pip \
    && echo "=== PIP - Before - End ===" \
    && echo "=== PIP - install west - Begin ===" \
    && pip install west \
    && echo "=== PIP - install west - End ===" \
    && echo "=== PIP - After - Begin ===" \
    && du -sh /root/.cache/pip \
    && west --version \
    && echo "=== PIP - After - End ==="

# ============================================================
# WEST
# ============================================================
FROM pip-stage AS west-stage

RUN GIT_TRACE=1 \
    GIT_CURL_VERBOSE=0 \
    west init \
    -o=--progress \
    -m https://github.com/zephyrproject-rtos/zephyr \
    --mr v4.4.2 \
    /opt/zephyrproject

ARG WEST_BUST=1

RUN --mount=type=cache,target=/root/.cache/west-git,sharing=locked \
    echo "========== WEST - Build with WEST_BUST=${WEST_BUST} ==========" \
    && echo "=== WEST - Before - Begin ===" \
    && du -sh /root/.cache/west-git \
    && find /root/.cache/west-git -maxdepth 4 -type d | head -30 \
    && echo "=== WEST - Before - End ===" \
    && echo "=== WEST - update - Begin ===" \
    && cd /opt/zephyrproject \
    && west update --auto-cache /root/.cache/west-git cmsis \
    && echo "=== WEST - update - End ===" \
    && echo "=== WEST - After - Begin ===" \
    && du -sh /root/.cache/west-git \
    && find /root/.cache/west-git -maxdepth 4 -type d | head -30 \
    && echo "=== WEST - After - End ==="

WORKDIR /workspaces
CMD ["/bin/bash"]
