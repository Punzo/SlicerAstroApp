# syntax=docker/dockerfile:1
#
# SlicerAstro in the web browser: the Linux package of SlicerAstroApp in the
# Selkies base image of LinuxServer (the desktop of the container streamed to
# the browser over a WebSocket, https://<host>:3001).
#
#   docker build -t slicerastro-web \
#     --build-context package=<directory of SlicerAstro-<version>-linux-amd64.tar.gz> \
#     --build-context app=<SlicerAstroApp source directory> \
#     Docker/web
#
# See README.md.

# Ubuntu 26.04, pinned by digest (update: docker pull, docker inspect RepoDigests)
ARG BASE_IMAGE=ghcr.io/linuxserver/baseimage-selkies:ubunturesolute@sha256:d4ae325a438128738bfb058ef4f8e9b08ff11233e450944c40c6de23d317b7c7
FROM ${BASE_IMAGE}

LABEL org.opencontainers.image.title="SlicerAstro (web)" \
      org.opencontainers.image.description="SlicerAstro in the web browser: 3D visualisation and analysis of astronomical data cubes" \
      org.opencontainers.image.source="https://github.com/Punzo/SlicerAstroApp" \
      org.opencontainers.image.licenses="BSD-3-Clause"

# X11 (Xvfb + Openbox): the package has the xcb platform plugin of Qt.
# OpenGL with Mesa (llvmpipe on the CPU, or the GPU of DRINODE).
# CUSTOM_USER: the user name of the sign in of the page (with PASSWORD)
ENV TITLE=SlicerAstro \
    CUSTOM_USER=slicerastro \
    PIXELFLUX_WAYLAND=false \
    RESTART_APP=true

# Libraries of the package not in the base image (libpulse0: Qt Multimedia,
# also in the base image for the sound of the page)
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      libpcre2-16-0 \
      libpulse0 \
      libxcb-cursor0 \
      libxcb-xinerama0 && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* /var/tmp/* /tmp/*

# The package (one SlicerAstro-*-linux-amd64.tar.gz in the "package" context)
RUN --mount=type=bind,from=package,target=/package \
    set -e; \
    set -- /package/SlicerAstro-*-linux-amd64.tar.gz; \
    if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then echo "one SlicerAstro-*-linux-amd64.tar.gz expected in the package context" >&2; exit 1; fi; \
    mkdir -p /opt/SlicerAstro; \
    tar -xzf "$1" -C /opt/SlicerAstro --strip-components=1 --no-same-owner; \
    test -x /opt/SlicerAstro/SlicerAstro

COPY --from=app SlicerAstroAppIcon.png /usr/share/selkies/www/icon.png
COPY root/ /

EXPOSE 3001
VOLUME /config
