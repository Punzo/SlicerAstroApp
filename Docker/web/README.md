SlicerAstro in the web browser
==============================

A Docker image with the Linux package of SlicerAstro on a desktop that is
streamed to the web browser ([Selkies](https://github.com/linuxserver/docker-baseimage-selkies)
of LinuxServer: H.264 video over a WebSocket). SlicerAstro starts by itself,
maximized, and starts again if it is closed.

![SlicerAstro in Chrome: the Workbench with WEIN069 and its SoFiA mask, streamed from a server (the address is an example)](https://raw.githubusercontent.com/Punzo/SlicerAstro/main/docs/images/web_browser.webp)

Run
---

With an NVIDIA GPU (proprietary driver and the NVIDIA Container Toolkit):

```bash
docker run -d --name slicerastro --shm-size=1g -p 3001:3001 \
  --runtime nvidia --gpus all --device /dev/nvidia-modeset \
  -e PASSWORD=<password> \
  -v slicerastro-config:/config \
  ghcr.io/punzo/slicerastroappweb:<version>
```

With an Intel or AMD GPU: `--device /dev/dri` in place of the second line;
without a GPU (rendering on the CPU): without it. Each release also has the
image as a file, `SlicerAstroAppWeb-<version>.docker.tar.gz`
(`docker load -i ...`: the image `slicerastroappweb:<version>`).

Open https://localhost:3001 (user `slicerastro`, the password; accept the
self-signed certificate). The image is published with the releases of
SlicerAstroApp. The full guide (GPU set-up, files, security, building) is in
the [SlicerAstro documentation](https://github.com/Punzo/SlicerAstro/blob/main/docs/user_guide/web.md).

- `/config` is the home folder of the user: settings, saved scenes and
  downloaded sample data stay in the volume.
- Files: the side panel of the web page uploads and downloads files (in
  `/config/Desktop`), or mount a data folder, e.g. `-v ~/data:/data`.
- Without `PASSWORD` the page has no login: always set one, and put the
  container behind an HTTPS reverse proxy (e.g. Caddy) to use it over a
  network. Anyone who can open the page can run code in the container (the
  Python console of SlicerAstro).
- More settings of the base image (resolution, encoder, frame rate, ...): the
  environment variables in the Selkies documentation.
- Virtual reality (AstroVR) with the WiVRn server of the same machine: start
  WiVRn first, then add
  `-e PUID=$(id -u) -e PGID=$(id -g) -v /run/user/$(id -u)/wivrn:/opt/wivrn-ipc:ro -v /var/lib/flatpak/app/io.github.wivrn.wivrn/current/active/files:/opt/wivrn:ro`
  (see the guide). `root/etc/s6-overlay/s6-rc.d/init-slicerastro`
  links the socket into the desktop and sets `XR_RUNTIME_JSON`.

Build
-----

From the SlicerAstroApp source directory, with a Linux package
(`SlicerAstro-<version>-linux-amd64.tar.gz`, see [BUILD.md](../../BUILD.md))
in `<package directory>`:

```bash
docker build -t slicerastroappweb \
  --build-context package=<package directory> \
  --build-context app=. \
  Docker/web
.github/ci/smoke-test-web.sh slicerastroappweb
```

The CI builds the image from the Linux package of each run and runs the same
smoke test; the release tags (`v*`) push it to ghcr.io.
