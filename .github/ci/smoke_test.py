"""Smoke test of a SlicerAstroApp package, run in the packaged application:
SlicerAstro --no-splash --testing --python-script smoke_test.py

Exit code 0 when the application, the SlicerAstro modules and the Python
packages work, 1 otherwise (each check printed)."""
import os
import sys
import tempfile
import traceback

import numpy as np
import slicer

failures = []


def check(name, function):
    try:
        result = function()
        print(f"SMOKE ok   {name}" + (f": {result}" if result not in (None, True) else ""))
    except Exception:
        failures.append(name)
        print(f"SMOKE FAIL {name}")
        traceback.print_exc()


def application():
    assert slicer.app.mainApplicationName == "SlicerAstro", slicer.app.mainApplicationName
    return f"{slicer.app.mainApplicationDisplayName} {slicer.app.applicationVersion}"


def modules():
    expected = ["AstroVolume", "AstroWorkbench", "AstroSmoothing", "AstroMasking", "AstroMomentMaps",
                "AstroProfiles", "AstroPVSlice", "AstroPVDiagram", "AstroModeling", "AstroReproject",
                "AstroStatistics", "AstroWelcome", "AstroSampleData", "AstroVO"]
    if sys.platform != "darwin":
        expected.append("VirtualReality")
    missing = [name for name in expected if not hasattr(slicer.modules, name.lower())]
    assert not missing, f"missing modules: {missing}"
    return f"{len(expected)} modules"


def pythonPackages():
    import importlib

    import astropy
    import astroquery
    import pyvo
    from astropy import units as u
    # the subpackages that SlicerAstro and the archives use (the package of
    # 3D Slicer leaves out "tests" folders: astropy imports astropy.tests)
    for name in ("astropy.io.fits", "astropy.wcs", "astropy.table", "astropy.time", "astropy.convolution",
                 "astropy.modeling", "pyvo.dal", "astroquery.simbad", "astroquery.vizier", "astroquery.ned",
                 "keyring"):
        importlib.import_module(name)
    from astropy.coordinates import SkyCoord
    galactic = SkyCoord(114.21374 * u.deg, 65.60268 * u.deg, frame="icrs").galactic
    assert abs(galactic.l.deg - 150.57) < 0.1, galactic
    return f"astropy {astropy.__version__}, pyvo {pyvo.__version__}, astroquery {astroquery.__version__}"


def ffmpeg():
    """The program of the MP4 and GIF movies, in the package imageio-ffmpeg:
    found by SlicerAstro, starts, and writes H.264."""
    import subprocess

    import imageio_ffmpeg
    folder = os.path.join(os.path.dirname(imageio_ffmpeg.__file__), "binaries")
    programs = [os.path.join(folder, name) for name in os.listdir(folder) if name.startswith("ffmpeg-")]
    assert len(programs) == 1, programs
    output = subprocess.run([programs[0], "-hide_banner", "-encoders"], capture_output=True, text=True, timeout=120)
    assert output.returncode == 0, output.stderr[-500:]
    assert "libx264" in output.stdout, output.stdout[-500:]
    assert slicer.qSlicerAstroFFmpegMessage().program(), "not found by SlicerAstro"
    return os.path.basename(programs[0])


def licences():
    """The licences of the third-party software, and where its source code is
    (the GPL asks for both)."""
    import glob

    folders = glob.glob(os.path.join(slicer.app.slicerHome, "share", "*", "qt-loadable-modules", "SlicerAstro", "Licenses"))
    assert len(folders) == 1, folders
    texts = {}
    for name in ("LICENSE", "README.md", "GPL-2.txt", "GPL-3.txt", "LGPL-3.txt"):
        with open(os.path.join(folders[0], name), encoding="utf-8") as file:
            texts[name] = file.read()
    # (the version written there is the one of the package)
    from importlib.metadata import version
    assert f"imageio-ffmpeg) {version('imageio-ffmpeg')} " in texts["README.md"].replace("\n", " "), "another FFmpeg"
    return ", ".join(texts)


def qtPlugins():
    import qt
    # SVG icons at any size (icon engine) and the CTK and Slicer widgets of
    # the .ui files of the Python modules (designer plugins)
    engines = [os.path.join(path, "iconengines") for path in qt.QCoreApplication.libraryPaths()]
    assert any(os.path.isdir(path) and any("svg" in name for name in os.listdir(path)) for path in engines), engines
    widgets = qt.QUiLoader().availableWidgets()
    for name in ("ctkCollapsibleButton", "qMRMLNodeComboBox"):
        assert name in widgets, f"{name} not available to the .ui files"
    return "SVG icon engine, designer plugins"


def skySearch():
    # the sky browser (AstroVO): its database (Qt SQLite) in a new VO folder,
    # a job of a worker process (PythonSlicer -m AstroVOLib.worker), HTTPS
    # downloads (TLS backend of Qt)
    browser = slicer.modules.astrovo.browser()
    assert browser.openDatabase(tempfile.mkdtemp()), browser.database().lastError()
    jobs = browser.jobManager()
    job = jobs.submitJob("ping", "smoke test", {})
    assert jobs.waitForJob(job, 120000), f"no answer of the worker\n{jobs.workerLog()}"
    state = jobs.job(job)
    assert state["state"] == "done", f"{state}\n{jobs.workerLog()}"
    assert jobs.supportsHttps(), "no TLS backend: no HTTPS downloads"
    return f"worker {jobs.pythonExecutable()}, HTTPS"


def loadCube():
    from astropy.io import fits
    data = np.zeros((6, 20, 24), dtype=np.float32)
    data[3, 10, 12] = 1.0
    header = fits.Header()
    for key, value in (("CTYPE1", "RA---SIN"), ("CRVAL1", 114.2), ("CDELT1", -0.002), ("CRPIX1", 12.0),
                       ("CTYPE2", "DEC--SIN"), ("CRVAL2", 65.6), ("CDELT2", 0.002), ("CRPIX2", 10.0),
                       ("CTYPE3", "VRAD"), ("CRVAL3", 0.0), ("CDELT3", 5000.0), ("CRPIX3", 1.0),
                       ("CUNIT3", "m/s"), ("BUNIT", "JY/BEAM"), ("BMAJ", 0.006), ("BMIN", 0.005), ("BPA", 0.0)):
        header[key] = value
    path = os.path.join(tempfile.mkdtemp(), "smoke.fits")
    fits.PrimaryHDU(data, header).writeto(path)
    node = slicer.util.loadVolume(path)
    assert node is not None and node.IsA("vtkMRMLAstroVolumeNode"), node
    assert node.GetImageData().GetDimensions() == (24, 20, 6)
    assert node.HasBeam()
    return node.GetName()


check("application", application)
check("SlicerAstro modules", modules)
check("Python packages (astropy, pyvo, astroquery)", pythonPackages)
check("FFmpeg", ffmpeg)
check("Licences", licences)
check("Qt plugins", qtPlugins)
check("Sky search (database, worker process, HTTPS)", skySearch)
check("FITS cube loaded as an astro volume", loadCube)
print("SMOKE", "FAILED: " + ", ".join(failures) if failures else "PASSED")
slicer.util.exit(1 if failures else 0)
