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
| 3D Slicer | [Punzo/Slicer](https://github.com/Punzo/Slicer), branch `slicerastro-app`: upstream `main` with the Markups measurement panel (Slicer PR #6662), the layout set up again after loading a scene, the packaging of Qt and Qt Multimedia, the macOS bundle fixes, the spin boxes of the segment editor effects with Qt 6, the 3D rendering of cubes larger than the GPU memory, less memory and time for the masks of large cubes, and VTK from Punzo/VTK | commit SHA |
| VTK | [Punzo/VTK](https://github.com/Punzo/VTK), branch `slicerastro-app`: the VTK of 3D Slicer with the OpenXR fixes for Linux (bare hands, passthrough) and the out-of-core GPU volume rendering; it needs the `v9.6.x` tags | pinned by `SuperBuild/External_VTK.cmake` of the Slicer branch |
| SlicerAstro | [Punzo/SlicerAstro](https://github.com/Punzo/SlicerAstro) | commit SHA |
| SlicerVirtualReality (Windows, Linux) | [Punzo/SlicerVirtualReality](https://github.com/Punzo/SlicerVirtualReality), branch `slicerastro-app`: upstream with the bindings of bare hands (`XR_EXT_hand_interaction`) | commit SHA |
| Python packages (astropy, pyvo, astroquery, ...) | PyPI wheels | `SuperBuild/Python/python-astro-requirements.txt` (versions and hashes) |
| FFmpeg, a separate program under the GPL-3 | in the PyPI wheels of [imageio-ffmpeg](https://github.com/imageio/imageio-ffmpeg) | with the Python packages; the same version in SlicerAstro, `AstroVolume/Widgets/qSlicerAstroFFmpeg.cxx` (installed on request in the extension) |

The third-party libraries of SlicerAstro (cfitsio, WCSLIB, FFTW, ERFA,
3DBarolo) come with its superbuild files (`SlicerAstro/SuperBuild`).

Prerequisites
-------------

The prerequisites of 3D Slicer: see the
[3D Slicer build instructions](https://slicer.readthedocs.io/en/latest/developer_guide/build_instructions/index.html)
for your platform (compiler, CMake 3.28 or newer, Git, Qt).

- Qt 6.8 or newer (the CI uses Qt 6.12) from the Qt online installer, with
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
      -DQt6_DIR:PATH=/path/to/Qt/6.12.x/gcc_64/lib/cmake/Qt6 \
      ../SlicerAstroApp
make -j<number of cores>
```

On Windows use the Visual Studio generator and build the Release
configuration of `SlicerAstroApp.sln`. On macOS add
`-DCMAKE_OSX_DEPLOYMENT_TARGET:STRING=15.0` (the minimum of 3D Slicer).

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

The CI (`.github/workflows/app.yml`) builds the 4 packages on every push
(not for a commit whose message contains `[skip ci]`, nor for changes of the
Markdown files and of `site/` only). A run on a tag `v<version>` (see *Making
a release* below) also makes a GitHub release with the packages of the
platforms that succeed:

- a draft, to check and publish by hand on the releases page;
- or published directly when the repository variable `AUTO_RELEASE` is
  `true` (Settings > Secrets and variables > Actions > Variables).

Every run smoke-tests the packages (they start, the modules and Python
packages load, a FITS cube loads). The CI also runs the tests of SlicerAstro
(the ones of its own CI, on Linux only there) on Linux, Windows and macOS, in
the build tree, after those of the forks (`.github/ci/test-app.sh`): the tests
Punzo/VTK adds to VTK (`.github/ci/vtk-tests`), and the ones of 3D Slicer for the
volume rendering, the segmentations and the segment editor. They run in the runs of a push, of a pull request, and the runs started by
hand (`gh workflow run app.yml -R Punzo/SlicerAstroApp`; without the tests:
`-f tests=false`). The releases do not run them: their packages are those of
the CI of the commit (below). The test logs, the application logs, the
timings of every test and the stacks of the slow ones are the artifacts
`test-logs-<platform>` of every run, also when the tests pass or run out of
time.

There are two kinds of release, as for 3D Slicer:

- **Stable**: a tag `vX.Y.Z` (e.g. `v2.0.0`). The version has no date, and the
  packages are named `SlicerAstro-X.Y.Z-<platform>`.
- **Preview**: a tag `vX.Y.Z-YYYY-MM-DD` (e.g. `v2.0.0-2026-12-11`, the date
  of the commit, UTC). The version keeps the date, the date of the tag
  (`SlicerAstro-X.Y.Z-YYYY-MM-DD-<platform>`), and the GitHub release is
  titled "SlicerAstro X.Y.Z-YYYY-MM-DD (Preview)".

Both kinds are published as the *Latest* release of GitHub, not as a
pre-release: the title and the download page say Preview. A new release
takes the place of the previous one as Latest; the previous one stays on the
releases page.

`X.Y.Z` must be the version of the application
(`Applications/SlicerAstroApp/slicer-application-properties.cmake`); other `v*`
tags stop the build. `main` builds Preview packages with the date of its
commit (UTC): the packages of the Preview release of that commit, which the
release reuses. The other branches and the pull requests build Experimental
packages with the date of the last commit.

The web image ([Docker/web](Docker/web/README.md): the Linux package in the
browser) is built and smoke-tested by every run; the release tags push it to
ghcr.io as `ghcr.io/punzo/slicerastroappweb:<version>`, and as `latest` (the
last stable release) or `preview` (the last preview release).

**Making a release**

A release is made with the **Release** workflow (on GitHub: the computer can
be off), or with a tag by hand (another commit than the head of `main`).

*With the Release workflow* (`.github/workflows/release.yml`, steps in
`.github/ci/release.sh`). Start it by hand: Actions > Release > Run workflow
(tick *Stable release* for a Stable one; leave *Internal* empty), or

```bash
gh workflow run release.yml -R Punzo/SlicerAstroApp                  # a Preview
gh workflow run release.yml -R Punzo/SlicerAstroApp -f stable=true   # a Stable release
gh run list -R Punzo/SlicerAstroApp -w Release -L 3                  # its run
```

It releases the head of `main`:

1. The name of the tag (`X.Y.Z`: the version of the application):
   `vX.Y.Z-YYYY-MM-DD` for a Preview (the date of the commit, UTC),
   `vX.Y.Z` for a Stable release (set the version first: a Stable tag is made
   once per version). If the tag exists, the workflow stops at once.
2. The packages. A Preview: the CI run of the push of that commit to `main`
   (it built the packages of the Preview of that commit and ran the tests),
   waited for if it is still running, and not run again. A Stable release,
   or a commit without that run: a run of `app.yml` on `main` with the input
   `release=<tag>`, which builds the packages of that release (its version,
   not that of a branch), without the tests; a push to `main` does not stop
   it, and its failed jobs (a build, the smoke test) run again, up to 3
   attempts, as at the time limit of a first build. A platform that still
   fails (or a CI run cancelled by a newer push) does not stop the release:
   step 4 builds it.
3. The tests of SlicerAstro's own CI: the Extension (Linux) run of the
   SlicerAstro commit of `CMakeLists.txt`. It must exist and pass (it is not
   run again).
4. Then the tag on the commit (an annotated tag), and the run of `app.yml` on
   the tag with the input `packages_run=<the run of step 2>`: its job
   `packages` (`.github/ci/reuse-packages.sh`) takes the package of each
   platform of step 2 that passed the smoke test and the startup test of the
   package (`.github/ci/tested-packages.sh`), and the release is made from
   them, in minutes. Only the platforms missing there (failed, cancelled,
   expired) are built again, without the tests of SlicerAstro; a package that
   does not pass the same two tests is not published. Failed jobs run again
   up to 3 attempts.

It checks the runs every 5 minutes. A job of GitHub stops after 6 hours:
before that, the workflow starts a new run of itself, which goes on where it
was (at most 8 runs, about 2 days). Its steps are notices in the summary of
the run. Cancel the run to stop it: nothing is tagged before step 4.

When a step fails, the workflow stops, and GitHub sends the e-mail of a failed
run:

- the tag exists already (a Preview of another commit of the same day, or
  the Stable release of that version): move it by hand (below), or set a new
  version;
- the CI (steps 2 and 3): fix it, or run SlicerAstro's CI again, then start
  the workflow again;
- the run of the tag (step 4) fails 3 times: the tag stays. Run its failed
  jobs again (its page in Actions), or start a new run of the tag:
  `gh workflow run app.yml -R Punzo/SlicerAstroApp --ref <tag> -f packages_run=<run of step 2>`
  (without `packages_run`: those of the CI run of the push of the commit to
  `main`, if any; the platforms missing are built again).

The workflows cost nothing while the repository is public: they use only the
standard runners of GitHub (free for public repositories, Linux, Windows and
macOS), not the larger runners, which are paid.

*A tag by hand* (another commit than the head of `main`, or without waiting
for the CI):

1. Tag the commit you tested (its CI passed), on `main`, with an annotated
   tag, and push only that tag (`git push --tags` would push every local
   tag). Do not tag a commit whose message contains `[skip ci]`: GitHub then
   runs no workflow for the pushed tag, not even the release (the Release
   workflow starts the run of its tag by hand: there `[skip ci]` does not
   matter).
2. Follow the run of the tag in the Actions tab, or with `gh` (below). It
   takes the packages of the CI run of the push of the commit to `main` (a
   Preview tag with the date of the commit: the same packages), builds those
   of the other platforms (no tests), and the release is made with the
   packages of the platforms that succeed.

The first time only, either way: the web image package on ghcr.io is private
when the CI creates it. Make it public on GitHub (the package page, Package
settings > Change visibility > Public), so that `docker pull` works without
logging in.

A new Preview by hand, with the date of the commit (UTC, here 2026-12-13):

```bash
git checkout main && git pull
git log --oneline -3                     # the commit to release, and its CI:
gh run list -R Punzo/SlicerAstroApp -L 3
TZ=UTC0 git log -1 --date=format-local:%F --format=%cd   # its date
git tag -a v2.0.0-2026-12-13 -m "SlicerAstro 2.0.0 Preview (2026-12-13)"
git push origin v2.0.0-2026-12-13
gh run list -R Punzo/SlicerAstroApp -L 3 # the run of the tag
gh run watch <run id> -R Punzo/SlicerAstroApp
gh release view v2.0.0-2026-12-13 -R Punzo/SlicerAstroApp   # once it is done
```

A Stable release (the version of `slicer-application-properties.cmake`, no
date):

```bash
git tag -a v2.0.0 -m "SlicerAstro 2.0.0"
git push origin v2.0.0
```

To tag another commit than the last one, give its hash after the tag name
(`git tag -a v2.0.0-2026-12-13 95fc9d3 -m "..."`).

Create the tag with git, not from the "Draft a new release" page of GitHub:
that page makes the release at once, and the release job of the tag then
fails because the release exists.

**Moving a tag** to another commit (e.g. a fix of the day, released under the
same Preview): the run of the moved tag takes the packages of the CI run of
the new commit when its date is that of the tag, and builds the others; if
the release of the tag exists, its packages are replaced once the run has
made them all (until then the release keeps the previous ones; the package of
a platform that fails is not replaced). The web image on ghcr.io is pushed earlier, as soon
as the Linux package and its smoke test succeed.

```bash
gh run list -R Punzo/SlicerAstroApp -L 3           # cancel a run of the tag still running
git tag -f -a v2.0.0-2026-12-13 <commit> -m "SlicerAstro 2.0.0 Preview (2026-12-13)"
git push -f origin refs/tags/v2.0.0-2026-12-13
```

Prefer a new Preview (the tag with the date of the commit) when the release has
been downloaded already: a moved tag replaces packages that users have, with
the same name.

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
  upstream `main` (drop the commits that upstream has now), push it (a
  forced push), and set its SHA in `CMakeLists.txt`. The SlicerAstro CI
  builds the extension against upstream 3D Slicer: its `SLICER_SHA`
  (`.github/ci/build-extension.sh` of SlicerAstro) follows the same
  upstream commit.
- SlicerAstro, SlicerVirtualReality: the SHA in `CMakeLists.txt`.
- Python packages: the versions in `Utilities/python_astro_requirements.py`,
  then `python3 Utilities/python_astro_requirements.py <pywin32-ctypes version>`
  writes the hashed lines (from PyPI) to replace the ones of
  `SuperBuild/Python/python-astro-requirements.txt`.

After an update: build, run the tests and check the package.
