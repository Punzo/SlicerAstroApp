Building SlicerAstro (SlicerAstroApp)
=====================================

SlicerAstroApp is a 3D Slicer custom application (structure of the
[SlicerCustomAppTemplate](https://github.com/KitwareMedical/SlicerCustomAppTemplate)).
Its superbuild builds 3D Slicer and its dependencies (VTK, ITK, CTK, Python,
...), then the bundled extensions SlicerAstro and SlicerVirtualReality, in one
build tree. A first build takes a few hours.

What is pinned (top-level `CMakeLists.txt`)
-------------------------------------------

| Source | Repository | Pin |
| --- | --- | --- |
| 3D Slicer | [Punzo/Slicer](https://github.com/Punzo/Slicer), branch `slicerastro-app`: upstream `main` and the Markups measurement panel (Slicer PR #6662) | commit SHA |
| SlicerAstro | [Punzo/SlicerAstro](https://github.com/Punzo/SlicerAstro) | commit SHA |
| SlicerVirtualReality (Windows, Linux) | [KitwareMedical/SlicerVirtualReality](https://github.com/KitwareMedical/SlicerVirtualReality) | commit SHA |
| Python packages (astropy, pyvo, astroquery, ...) | PyPI wheels | `SuperBuild/Python/python-astro-requirements.txt` (versions and hashes) |

The third-party libraries of SlicerAstro (cfitsio, WCSLIB, FFTW, ERFA,
3DBarolo) come with its superbuild files (`SlicerAstro/SuperBuild`).

Prerequisites
-------------

The prerequisites of 3D Slicer: see the
[3D Slicer build instructions](https://slicer.readthedocs.io/en/latest/developer_guide/build_instructions/index.html)
for your platform (compiler, CMake 3.28 or newer, Git, Qt).

- Qt 6.8 or newer (the CI uses Qt 6.11) from the Qt online installer, with
  the Qt 5 Compatibility, Qt Svg, Qt State Machine and Qt Multimedia modules
  (Qt WebEngine is not needed). Qt Multimedia plays the music of AstroVR
  (`Slicer_BUILD_MULTIMEDIA_SUPPORT`, on); the packages include its backends
  (`plugins/multimedia`) with the FFmpeg libraries of Qt and the Qt Quick
  libraries that the FFmpeg backend loads.
- Linux: the X11/OpenGL development packages listed in the 3D Slicer
  instructions, `libcrypt-dev` (Python 3.12) and `patchelf` (the OpenVR
  library of the virtual reality support). The Linux packages are built
  on Ubuntu 22.04 and run on Linux distributions with glibc 2.35 or newer
  (Ubuntu 22.04, Debian 12 and newer) and the PulseAudio client library
  (`libpulse0`, for Qt Multimedia: on every desktop, also with PipeWire).
- Windows: Visual Studio 2022 and NSIS 3 (installer).
- macOS: Xcode command line tools; build with
  `LDFLAGS=-Wl,-headerpad_max_install_names` in the environment (room for the
  install names written by the packaging, as `.github/ci/build-app.sh` does).

Build
-----

```bash
git clone https://github.com/Punzo/SlicerAstroApp.git
mkdir SlicerAstroApp-build
cd SlicerAstroApp-build
cmake -DCMAKE_BUILD_TYPE:STRING=Release \
      -DQt6_DIR:PATH=/path/to/Qt/6.11.x/gcc_64/lib/cmake/Qt6 \
      ../SlicerAstroApp
make -j<number of cores>
```

On Windows use the Visual Studio generator and build the Release
configuration of `SlicerAstroApp.sln`. On macOS add
`-DCMAKE_OSX_DEPLOYMENT_TARGET:STRING=14.0` (the minimum of 3D Slicer).

The application is `SlicerAstroApp-build/Slicer-build/SlicerAstro`.

Development with local checkouts
--------------------------------

Each source can be a local checkout instead of the pinned commit (the folder
must be named after the project):

```bash
cmake -Dslicersources_SOURCE_DIR:PATH=/path/to/Slicer \
      -DSlicerAstro_SOURCE_DIR:PATH=/path/to/SlicerAstro \
      -DSlicerVirtualReality_SOURCE_DIR:PATH=/path/to/SlicerVirtualReality \
      ...
```

Tests
-----

The tests of SlicerAstro are part of the build tree of the application
(`BUILD_TESTING`, on by default); they run in the application:

```bash
cd SlicerAstroApp-build/Slicer-build
ctest -R Astro -j8
```

On Linux with Xvfb installed, the tests with windows run on their own virtual
displays (`SLICERASTRO_TEST_DISPLAYS`, 8 by default), in parallel and off
your desktop; without Xvfb they use the display of the session, one at a time.

Package
-------

```bash
cd SlicerAstroApp-build/Slicer-build
make package
```

- Linux: `SlicerAstro-<version>-linux-amd64.tar.gz`
- Windows: `SlicerAstro-<version>-win-amd64.exe` (NSIS installer)
- macOS: `SlicerAstro-<version>-macosx-<arch>.dmg`

Check a package with a clean home folder (no settings of a previous run):
it opens on the AstroWorkbench, the samples load, and
`import astropy, pyvo, astroquery` works in the Python console.

Release
-------

The CI (`.github/workflows/app.yml`) builds the 4 packages on every push.
A tag `v<version>` (see *Making a release* below) also makes a GitHub
release with the packages, once all the platforms succeed:

- a draft, to check and publish by hand on the releases page;
- or published directly when the repository variable `AUTO_RELEASE` is
  `true` (Settings > Secrets and variables > Actions > Variables).

There are two kinds of release, as for 3D Slicer:

- **Stable**: a tag `vX.Y.Z` (e.g. `v2.0.0`). The version has no date, and the
  packages are named `SlicerAstro-X.Y.Z-<platform>`.
- **Preview**: a tag `vX.Y.Z-YYYY-MM-DD` (e.g. `v2.0.0-2026-12-11`, the date
  of the day). The version keeps the date, the date of the tag
  (`SlicerAstro-X.Y.Z-YYYY-MM-DD-<platform>`), and the GitHub release is a
  pre-release titled "SlicerAstro X.Y.Z-YYYY-MM-DD (Preview)".

`X.Y.Z` must be the version of the application
(`Applications/SlicerAstroApp/slicer-application-properties.cmake`); other `v*`
tags stop the build. The branches build with the date of the last commit.

The web image ([Docker/web](Docker/web/README.md): the Linux package in the
browser) is built and smoke-tested by every run; the release tags push it to
ghcr.io as `ghcr.io/punzo/slicerastroappweb:<version>`, and as `latest` (the
last stable release) or `preview` (the last preview release).

**Making a release**

1. Tag the commit you tested, on `main`, with an annotated tag, and push only
   that tag (`git push --tags` would push every local tag):

   ```bash
   git checkout main && git pull
   git log --oneline -1          # the commit to release
   git tag -a v2.0.0-2026-12-11 -m "SlicerAstro 2.0.0 Preview (2026-12-11)"
   git push origin v2.0.0-2026-12-11
   ```

   To tag another commit, give its hash after the tag name.
2. Follow the run of the tag in the Actions tab, or with
   `gh run list -R Punzo/SlicerAstroApp -L 3` and
   `gh run watch <run id> -R Punzo/SlicerAstroApp`.
3. The first time only: the web image package on ghcr.io is private when the
   CI creates it. Make it public on GitHub (the package page, Package settings >
   Change visibility > Public), so that `docker pull` works without logging in.

Create the tag with git, not from the "Draft a new release" page of GitHub:
that page makes the release at once, and the release job of the tag then
fails because the release exists.

To move a tag to another commit, do it only before its release exists: cancel
the run of the tag, then

```bash
git push origin :refs/tags/v2.0.0-2026-12-11   # delete the tag on GitHub
git tag -d v2.0.0-2026-12-11                   # delete the local tag
git tag -a v2.0.0-2026-12-11 <commit> -m "SlicerAstro 2.0.0 Preview (2026-12-11)"
git push origin v2.0.0-2026-12-11
```

Never move the tag of a published release: make a new release (for a Preview,
the tag with the date of the day).

What the application adds to the extension
------------------------------------------

The behaviour of SlicerAstro (theme of the whole application, the
AstroWorkbench at startup, menus) is in the SlicerAstro extension, which
detects that it runs in the application. The application adds:

- `Applications/SlicerAstroApp/Main.cxx`: the startup, with the splash screen
  of SlicerAstro (`qSlicerAstroAppSplashScreen`: version, loading message,
  progress bar over the artwork `Resources/Images/SplashScreen.png`, made by
  `Utilities/render_splash.py` in the application: a 3D rendering of the
  sample WEIN069);
- the main window (`qSlicerAstroAppMainWindow`: icon, About);
- branding (`Resources/Icons`, `Resources/Images`) and the default settings
  (`Resources/Settings/DefaultSettings.ini`);
- the Python packages (`SuperBuild/External_python-astro-requirements.cmake`).

Updating the pins
-----------------

- 3D Slicer: rebase the `slicerastro-app` branch of Punzo/Slicer on the
  upstream `main`, push it, and set its SHA in `CMakeLists.txt`.
- SlicerAstro, SlicerVirtualReality: the SHA in `CMakeLists.txt`.
- Python packages: the versions in `Utilities/python_astro_requirements.py`,
  then `python3 Utilities/python_astro_requirements.py <pywin32-ctypes version>`
  writes the hashed lines (from PyPI) to replace the ones of
  `SuperBuild/Python/python-astro-requirements.txt`.

After an update: build, run the tests and check the package.
