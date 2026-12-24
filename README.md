<img src="SlicerAstroAppIcon.png" width="160">

SlicerAstro
===========

SlicerAstro is an application for the 3D visualisation and analysis of
astronomical data cubes (HI and other spectral-line data). It is
[3D Slicer](https://www.slicer.org) with the
[SlicerAstro extension](https://github.com/Punzo/SlicerAstro) built in: it
opens on the AstroWorkbench, the SlicerAstro interface around the views
(datasets, channel scrubber, smoothing, masks, moment maps, profiles,
position-velocity diagrams, 3DBarolo models, reprojection, saved scenes).

The application contains everything it needs and works offline:

- the SlicerAstro extension and the 3D Slicer modules it uses (no medical
  modules, no extensions manager);
- the Python packages of SlicerAstro: astropy, pyvo and astroquery;
- the FFmpeg program, for the MP4 and GIF movies of the views.

SlicerAstro 2.0 is built on the current 3D Slicer (5.13) with Qt 6.

![The AstroWorkbench with the HI cube WEIN069: channel map, position-velocity slice and 3D view](https://raw.githubusercontent.com/Punzo/SlicerAstro/main/docs/_static/AstroWorkbench.png)

Download
--------

Download page: <https://www.davidepunzo.com/SlicerAstroApp/> (the package
for your system, the other platforms and the web image).

Packages for Windows, Linux and macOS are attached to the
[releases](https://github.com/Punzo/SlicerAstroApp/releases) of this
repository.

- **Linux**: extract the `.tar.gz` archive and run `SlicerAstro` in the
  extracted folder. At its first start it adds itself to the applications of
  the desktop (`~/.local/share/applications/slicerastro.desktop`, with its
  icon): SlicerAstro is then in the applications list and in the dock (e.g.
  Ubuntu) with its icon. The entry follows the copy last started.
- **Windows**: run the installer (it installs for the current user, no
  administrator rights needed).
- **macOS** (15 or later): open the `.dmg` and drag SlicerAstro into
  Applications.

The packages are not signed with a certificate (Windows) nor notarized by
Apple (macOS). On first start, Windows SmartScreen shows "Windows protected
your PC": choose *More info* > *Run anyway*. macOS does not open the
application ("Apple could not verify “SlicerAstro” is free of malware"):
click *Done*, then *Open Anyway* in System Settings > Privacy & Security (and
confirm with your password). If it still does not open after *Open Anyway* (no
window, no message), allow its executable too: *Show Package Contents* of the
application, double-click *Contents/MacOS/SlicerAstro* (it starts in a Terminal
window) and allow it in the same way; it then also opens from Applications. Or,
in the Terminal:
`xattr -dr com.apple.quarantine /Applications/SlicerAstro*.app` (if macOS
answers "Operation not permitted", use the steps above).

Virtual reality
---------------

AstroVR shows the 3D view of SlicerAstro in a virtual reality headset. The
data float in front of you, under the Milky Way or in your own room
(passthrough): move and zoom them with the controllers or your bare hands,
and paint masks in 3D.

AstroVR runs on Linux and Windows (not on macOS), with OpenXR runtimes
(WiVRn, Monado, Meta Horizon Link) and with SteamVR. It has been tested only
with a Meta Quest 3:

| Setup | Status |
|---|---|
| Linux, WiVRn (OpenXR) | Everything works, hand tracking included |
| Windows, Meta Horizon Link (OpenXR) | Works with the controllers; hand tracking is not fully supported |
| Linux, SteamVR | Tried briefly: neither the controllers nor hand tracking seemed to work |

Other headsets and runtimes are untested. Setup and use:
[Virtual reality](https://slicerastro.readthedocs.io/en/latest/user_guide/virtual_reality.html)
in the SlicerAstro documentation.

<table>
<tr>
<td width="50%"><img src="https://raw.githubusercontent.com/Punzo/SlicerAstro/main/docs/images/astrovr_scene.webp" alt="AstroVR: WEIN069 in the orb, under the Milky Way"></td>
<td width="50%"><img src="https://raw.githubusercontent.com/Punzo/SlicerAstro/main/docs/images/astrovr_mask.webp" alt="AstroVR: the SoFiA mask of WEIN069 in the orb"></td>
</tr>
</table>

Documentation
-------------

- [SlicerAstro documentation](https://slicerastro.readthedocs.io): user
  guide of the extension and of the AstroWorkbench.
- [Tutorials](https://slicerastro.readthedocs.io/en/latest/tutorials/index.html):
  step by step on the WEIN069 sample, from the first cube to the moment maps,
  3DBarolo and virtual reality.
- [Python scripting](https://slicerastro.readthedocs.io/en/latest/user_guide/scripting.html):
  run the modules, turn the 3D view and make movies from Python.
- [BUILD.md](BUILD.md): building the application from source.

Citing
------

Punzo, D., van der Hulst, J. M., Roerdink, J. B. T. M., Fillion-Robin, J. C.,
Yu, L. 2017, SlicerAstro: a 3-D interactive visual analytics tool for HI
data, Astronomy and Computing, 19, 45, doi:[10.1016/j.ascom.2017.03.004](https://doi.org/10.1016/j.ascom.2017.03.004).

SlicerAstro is registered in the Astrophysics Source Code Library (ASCL) as
[ascl:1611.021](https://ascl.net/1611.021) (indexed in ADS as
[2016ascl.soft11021P](https://ui.adsabs.harvard.edu/abs/2016ascl.soft11021P)).

License
-------

SlicerAstro is distributed under the BSD 3-Clause License, 3D Slicer under the
3D Slicer license: see [LICENSE](LICENSE). The packages contain other software
with its own licenses, among them 3DBarolo and FFTW (GPL-2) and the FFmpeg
program (GPL-3): see
[Licence](https://slicerastro.readthedocs.io/en/latest/about/license.html).
