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
A tag `v<version>` (e.g. `git tag v2.0.0 && git push origin v2.0.0`) also
makes a GitHub release with the packages, once all the platforms succeed:

- a draft, to check and publish by hand on the releases page;
- or published directly when the repository variable `AUTO_RELEASE` is
  `true` (Settings > Secrets and variables > Actions > Variables).

A tag `vX.Y.Z` is a stable release: it must be the version of the
application (`Applications/SlicerAstroApp/slicer-application-properties.cmake`),
and the packages are named `SlicerAstro-X.Y.Z-<platform>`. The other tags (e.g.
`v2.0.0-rc1`) and the branches add the build date to the version
(`SlicerAstro-X.Y.Z-<date>-<platform>`).

The web image ([Docker/web](Docker/web/README.md): the Linux package in the
browser) is built and smoke-tested by every run; the `v*` tags push it to
ghcr.io (`ghcr.io/punzo/slicerastroappweb:X.Y.Z`, and `latest` for `vX.Y.Z`).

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
