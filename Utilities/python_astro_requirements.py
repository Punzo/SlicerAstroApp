"""Hashed requirements (Slicer format): every wheel of each pinned version, from PyPI."""
import json
import sys
import urllib.request

PACKAGES = [
    # (name, version, environment marker, why)
    ("astropy", "8.0.3", None, "astronomy core: FITS, WCS, units, coordinates, VOTable, SAMP"),
    ("pyerfa", "2.0.1.5", None, "required by astropy (ERFA: time and coordinate transformations)"),
    ("astropy-iers-data", "0.2026.11.23.0.35.53", None, "required by astropy (Earth rotation tables, offline)"),
    ("PyYAML", "6.0.4", None, "required by astropy"),
    ("pyvo", "1.10.0", None, "Virtual Observatory client (TAP, SIA, SSA, DataLink, SODA)"),
    ("astroquery", "0.4.11", None, "queries of the astronomical archives"),
    ("beautifulsoup4", "4.15.0", None, "required by astroquery"),
    ("soupsieve", "4.1.3", None, "required by beautifulsoup4"),
    ("typing_extensions", "4.16.0", None, "required by beautifulsoup4 (installed by Slicer only with DICOM)"),
    ("html5lib", "1.1", None, "required by astroquery"),
    ("webencodings", "0.6.1", None, "required by html5lib"),
    ("keyring", "25.7.0", None, "required by astroquery (archive logins)"),
    ("jaraco.classes", "3.4.0", None, "required by keyring"),
    ("jaraco.context", "6.1.2", None, "required by keyring"),
    ("jaraco.functools", "4.6.0", None, "required by keyring"),
    ("more-itertools", "11.2.1", None, "required by jaraco.classes and jaraco.functools"),
    ("SecretStorage", "3.5.0", 'sys_platform == "linux"', "required by keyring on Linux"),
    ("jeepney", "0.9.0", 'sys_platform == "linux"', "required by keyring and SecretStorage on Linux"),
    ("cryptography", "50.0.2", 'sys_platform == "linux"', "required by SecretStorage"),
    ("cffi", "2.1.1", 'sys_platform == "linux"', "required by cryptography"),
    ("pycparser", "3.12", 'sys_platform == "linux"', "required by cffi"),
    ("pywin32-ctypes", sys.argv[1], 'sys_platform == "win32"', "required by keyring on Windows"),
    ("imageio-ffmpeg", "0.8.2", None, "the FFmpeg program (GPL-3): MP4 and GIF movies of the views"),
]

out = []
for name, version, marker, why in PACKAGES:
    with urllib.request.urlopen(f"https://pypi.org/pypi/{name}/{version}/json") as response:
        data = json.load(response)
    hashes = [f["digests"]["sha256"] for f in data["urls"] if f["packagetype"] == "bdist_wheel"]
    if not hashes:
        sys.exit(f"no wheel for {name} {version}")
    spec = f"{name}=={version}" + (f" ; {marker}" if marker else "")
    out.append(f"  # [{name}]")
    out.append(f"  # {why}")
    pad = " " * (len(spec) + 3)
    out.append(f"  {spec} --hash=sha256:{hashes[0]}" + "".join(f" \\\n{pad}--hash=sha256:{h}" for h in hashes[1:]))
    out.append(f"  # [/{name}]")
    print(name, version, len(hashes), "wheels", file=sys.stderr)
print("\n".join(out))
