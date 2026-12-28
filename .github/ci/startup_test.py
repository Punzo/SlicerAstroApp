"""Startup of the application as a user starts it (startup-test.sh): not
with --testing, so the AstroWorkbench opens. Checks that it opens within
STARTUP_LIMIT seconds of the launch and that the interface stays responsive:
the event loop is timed every 50 ms, from the start of this script until the
end, while the application settles (STARTUP_SETTLE seconds), while the pages
of the rail open as a user clicks them, and while the WEIN069 sample is
downloaded and loaded from the Home page (as a click on its thumbnail),
within STARTUP_SAMPLE_LIMIT seconds. The longest stall must stay under
STARTUP_STALL_LIMIT seconds. Screenshots of the whole window, once open and
with the sample shown, in STARTUP_OUT (startup.png, wein069.png). The
launcher has no splash screen of its own: it can stay over the main window
(Linux and Windows; no launcher on macOS). The window opens maximized (without
a window manager, as with Xvfb: its state only).

Prints STARTUP lines (the results, each stall of more than a second), then
STARTUP PASSED or STARTUP FAILED: ...; exit code 0 or 1.

Environment: STARTUP_T0 (the time of the launch, seconds since the epoch),
STARTUP_LIMIT (default 300), STARTUP_STALL_LIMIT (default 15),
STARTUP_SETTLE (default 20), STARTUP_PAGE_WAIT (default 3),
STARTUP_SAMPLE_LIMIT (default 300), STARTUP_SAMPLE_SETTLE (default 10),
STARTUP_OUT (the folder of the screenshots; none without it)."""

import configparser
import os
import sys
import time
import traceback

import qt

import slicer

T0 = float(os.environ.get("STARTUP_T0") or time.time())
LIMIT = float(os.environ.get("STARTUP_LIMIT", "300"))
STALL_LIMIT = float(os.environ.get("STARTUP_STALL_LIMIT", "15"))
SETTLE = float(os.environ.get("STARTUP_SETTLE", "20"))
PAGE_WAIT = float(os.environ.get("STARTUP_PAGE_WAIT", "3"))
SAMPLE_LIMIT = float(os.environ.get("STARTUP_SAMPLE_LIMIT", "300"))
SAMPLE_SETTLE = float(os.environ.get("STARTUP_SAMPLE_SETTLE", "10"))
OUT = os.environ.get("STARTUP_OUT", "")
PAGES = ("home", "sky", "scenes", "data")
SAMPLE = "WEIN069"
TICK_MS = 50


def report(message):
    print(f"STARTUP {message}", flush=True)


class StartupMonitor:
    def __init__(self):
        self.started = time.monotonic()
        self.last = self.started
        self.phase = "startup"
        self.phaseStart = self.started
        self.longest = {}  # phase: longest stall (s)
        self.stalls = []  # (phase, seconds since the launch, stall)
        self.failures = []
        self.opened = None  # seconds from the launch to the open Workbench
        self.pages = list(PAGES)
        self.sampleResult = None  # (loaded, seconds) once the sample is loaded
        self.checkLauncherSplashScreen()
        self.timer = qt.QTimer()
        self.timer.setInterval(TICK_MS)
        self.timer.connect("timeout()", self.tick)
        report(f"script started {time.time() - T0:.1f} s after the launch")
        self.timer.start()

    def sinceLaunch(self):
        return time.time() - T0

    def checkLauncherSplashScreen(self):
        if sys.platform == "darwin":
            return
        path = os.path.join(slicer.app.slicerHome, "bin", "SlicerAstroLauncherSettings.ini")
        settings = configparser.ConfigParser(interpolation=None, strict=False)
        settings.optionxform = str
        settings.read(path, encoding="utf-8")
        disabled = settings.get("General", "launcherNoSplashScreen", fallback="")
        if disabled == "true":
            report("ok   no splash screen of the launcher")
        else:
            self.failures.append(f"the splash screen of the launcher is enabled (launcherNoSplashScreen={disabled} in {path})")

    def checkMaximized(self):
        mainWindow = slicer.util.mainWindow()
        available = mainWindow.screen().availableGeometry
        text = f"window of {mainWindow.width}x{mainWindow.height} on {available.width()}x{available.height()} pixels"
        if mainWindow.maximized or mainWindow.frameGeometry.width() >= available.width():
            report(f"ok   {text}, maximized")
        else:
            self.failures.append(f"{text}: not maximized")

    def setPhase(self, phase):
        self.phase = phase
        self.phaseStart = time.monotonic()

    def tick(self):
        try:
            now = time.monotonic()
            stall = now - self.last - TICK_MS / 1000.
            self.last = now
            if stall > self.longest.get(self.phase, 0.):
                self.longest[self.phase] = stall
            if stall > 1.:
                self.stalls.append((self.phase, self.sinceLaunch(), stall))
                report(f"stall of {stall:.1f} s ({self.phase}, {self.sinceLaunch():.0f} s after the launch)")
            self.step(now)
        except Exception:
            traceback.print_exc()
            self.failures.append("exception in the monitor")
            self.finish()

    def step(self, now):
        if self.phase == "startup":
            workbench = getattr(slicer.modules, "astroWorkbenchInstance", None)
            if workbench is not None and workbench.active and slicer.util.mainWindow().isVisible():
                self.opened = self.sinceLaunch()
                report(f"ok   AstroWorkbench open {self.opened:.1f} s after the launch")
                self.setPhase("settle")
            elif self.sinceLaunch() > LIMIT:
                self.failures.append(f"AstroWorkbench not open {LIMIT:.0f} s after the launch")
                self.finish()
        elif self.phase == "settle" or self.phase.startswith("page "):
            if now - self.phaseStart >= (SETTLE if self.phase == "settle" else PAGE_WAIT):
                if self.phase == "settle":
                    self.checkMaximized()
                    self.screenshot("startup.png")
                self.nextPage()
        elif self.phase == "sample":
            if self.sampleResult is not None:
                loaded, seconds = self.sampleResult
                if loaded:
                    report(f"ok   sample {SAMPLE} loaded in {seconds:.1f} s")
                    self.setPhase("sample shown")
                else:
                    self.failures.append(f"sample {SAMPLE} not loaded (see the log of the application)")
                    self.screenshot("wein069.png")
                    self.finish()
            elif now - self.phaseStart > SAMPLE_LIMIT:
                self.failures.append(f"sample {SAMPLE} not loaded within {SAMPLE_LIMIT:.0f} s")
                self.screenshot("wein069.png")
                self.finish()
        elif self.phase == "sample shown":
            if now - self.phaseStart >= SAMPLE_SETTLE:
                self.screenshot("wein069.png")
                self.finish()

    def screenshot(self, name):
        """The whole main window (views included) in STARTUP_OUT."""
        if not OUT:
            return
        try:
            path = os.path.join(OUT, name)
            image = slicer.util.mainWindow().grab()
            if image.save(path):
                report(f"screenshot {name} ({image.width()}x{image.height()})")
            else:
                report(f"screenshot {name}: not saved")
        except Exception as error:
            report(f"screenshot {name}: {error}")

    def loadSample(self):
        """WEIN069 as a click on its thumbnail on the Home page: downloaded
        without blocking the application, then loaded and shown."""
        workbench = slicer.modules.astroWorkbenchInstance
        home = workbench.home
        button = workbench.rail.buttons.get("home")
        if button is not None and button.enabled:
            button.click()
        self.setPhase("sample")
        started = time.monotonic()

        def onLoaded(name, loaded):
            if name == SAMPLE and self.sampleResult is None:
                self.sampleResult = (bool(loaded), time.monotonic() - started)

        self.onLoaded = onLoaded
        home.connect("sampleLoaded(QString,bool)", onLoaded)
        if SAMPLE not in list(home.sampleNames()):
            self.failures.append(f"no sample {SAMPLE} on the Home page")
            self.finish()
            return
        if not home.loadSample(SAMPLE):
            self.sampleResult = (False, time.monotonic() - started)
        report(f"sample {SAMPLE}: loading from the Home page")

    def nextPage(self):
        if not self.pages:
            self.loadSample()
            return
        name = self.pages.pop(0)
        button = slicer.modules.astroWorkbenchInstance.rail.buttons.get(name)
        if button is None or not button.enabled:
            report(f"page {name}: no button")
            self.nextPage()
            return
        self.setPhase(f"page {name}")
        clicked = time.monotonic()
        button.click()
        report(f"page {name}: clicked, {time.monotonic() - clicked:.2f} s in the click")

    def finish(self):
        self.timer.stop()
        for phase, longest in self.longest.items():
            report(f"longest stall {longest:.2f} s ({phase})")
        worst = max(self.longest.values(), default=0.)
        if worst > STALL_LIMIT:
            phase = max(self.longest, key=self.longest.get)
            self.failures.append(f"the interface stalled {worst:.1f} s ({phase}; limit {STALL_LIMIT:.0f} s)")
        # the renderer of the 3D views chosen at startup (settings not
        # chosen: the GPU, the CPU without a graphics card on macOS)
        try:
            renderer = slicer.modules.astrovolume.logic().GetVolumeRenderingMethod()
        except Exception as error:
            renderer = f"unknown ({error})"
        report(f"renderer of the 3D views: {renderer}")
        sample = (f"{SAMPLE} loaded in {self.sampleResult[1]:.1f} s"
                  if self.sampleResult and self.sampleResult[0] else f"{SAMPLE} not loaded")
        if self.opened is not None:
            report(f"summary: AstroWorkbench open after {self.opened:.1f} s, {sample}, longest stall {worst:.2f} s, "
                   f"{len(self.stalls)} stalls of more than 1 s, renderer {renderer}")
        report("FAILED: " + "; ".join(self.failures) if self.failures else "PASSED")
        slicer.util.exit(1 if self.failures else 0)


monitor = StartupMonitor()
