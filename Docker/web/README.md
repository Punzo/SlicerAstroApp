SlicerAstro in the web browser
==============================

A Docker image with the Linux package of SlicerAstro on a desktop that is
streamed to the web browser ([Selkies](https://github.com/linuxserver/docker-baseimage-selkies)
of LinuxServer: H.264 video over a WebSocket). SlicerAstro starts by itself,
maximized, and starts again if it is closed.

Run
---

```bash
docker run -d --name slicerastro --shm-size=1g -p 3001:3001 \
  -e PASSWORD=<password> \
  -v slicerastro-config:/config \
  ghcr.io/punzo/slicerastroapp-web:<version>
```

Open https://localhost:3001 (user `abc`, the password; accept the self-signed
certificate). The image is published with the releases of SlicerAstroApp.

- `/config` is the home folder of the user: settings, saved scenes and
  downloaded sample data stay in the volume.
- Files: the side panel of the web page uploads and downloads files (in
  `/config/Desktop`), or mount a data folder, e.g. `-v ~/data:/data`.
- Without `PASSWORD` the page has no login: always set one, and put the
  container behind an HTTPS reverse proxy (e.g. Caddy) to use it over a
  network. Anyone who can open the page can run code in the container (the
  Python console of SlicerAstro).
- Rendering is done on the CPU (Mesa llvmpipe). With a GPU: `--device /dev/dri`
  (Intel, AMD) or `--gpus all` (NVIDIA), see the
  [Selkies documentation](https://docs.linuxserver.io/selkies/) for the GPU
  settings (`DRINODE`, `DRI_NODE`).
- More settings of the base image (resolution, encoder, frame rate, ...): the
  environment variables in the Selkies documentation.

Build
-----

From the SlicerAstroApp source directory, with a Linux package
(`SlicerAstro-<version>-linux-amd64.tar.gz`, see [BUILD.md](../../BUILD.md))
in `<package directory>`:

```bash
docker build -t slicerastroapp-web \
  --build-context package=<package directory> \
  --build-context app=. \
  Docker/web
.github/ci/smoke-test-web.sh slicerastroapp-web
```

The CI builds the image from the Linux package of each run and runs the same
smoke test; the release tags (`v*`) push it to ghcr.io.
