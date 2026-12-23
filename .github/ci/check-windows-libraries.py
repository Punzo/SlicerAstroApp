"""Check that every DLL imported by the programs and libraries of an installed
Windows package is in the package or is a DLL of Windows (the application
stops loading a module at the first missing one: this lists all of them).

    python check-windows-libraries.py <install dir>      (pip install pefile)
"""

import os
import re
import sys

import pefile

# DLLs of Windows (System32) and of the Visual C++ runtime installed with it.
# dxva2 (DirectX Video Acceleration) and evr (Enhanced Video Renderer), used
# by the Qt Multimedia plugins, are part of desktop Windows (Media Foundation)
# but missing on the Windows Server image of the CI runners. mscms (Windows
# Color System): the platform plugin of Qt 6.12 (qwindows.dll). avicap32
# (Video for Windows): the FFmpeg program of imageio-ffmpeg.
SYSTEM = re.compile(
    r"^(api-ms-|ext-ms-|kernel32|kernelbase|ntdll|user32|gdi32|gdiplus|advapi32|shell32|shlwapi|ole32|oleaut32|"
    r"oleacc|comdlg32|comctl32|ws2_32|wsock32|winmm|version|imm32|setupapi|cfgmgr32|crypt32|bcrypt|ncrypt|"
    r"secur32|sspicli|dwmapi|uxtheme|netapi32|userenv|iphlpapi|dnsapi|wtsapi32|opengl32|glu32|dbghelp|"
    r"imagehlp|psapi|rpcrt4|mpr|winspool|d3d|dxgi|dwrite|dcomp|authz|normaliz|wininet|winhttp|powrprof|"
    r"propsys|mf|hid|shcore|msimg32|usp10|wldap32|avrt|ksuser|mmdevapi|ntdsapi|virtdisk|credui|cryptui|msi|"
    r"wintrust|msvcrt|msvcp140|vcruntime140|vcomp140|concrt140|ucrtbase|comsupp|uiautomationcore|wer|esent|"
    r"clbcatq|cabinet|xmllite|icuuc|icuin|icu\.dll|dxcore|vulkan-1|dxva2|evr\.dll|mscms|avicap32)", re.I)


def main(root):
    present = set()
    files = []
    for directory, _dirs, names in os.walk(root):
        for name in names:
            if name.lower().endswith((".dll", ".pyd", ".exe")):
                present.add(name.lower())
                files.append(os.path.join(directory, name))
    missing = {}
    for path in files:
        try:
            pe = pefile.PE(path, fast_load=True)
            pe.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"]])
        except pefile.PEFormatError:
            continue
        for entry in getattr(pe, "DIRECTORY_ENTRY_IMPORT", []):
            dll = entry.dll.decode(errors="replace").lower()
            if dll not in present and not SYSTEM.match(dll):
                missing.setdefault(dll, []).append(os.path.relpath(path, root))
    if missing:
        print("== DLLs not found:")
        for dll, users in sorted(missing.items()):
            print(f"  {dll}: {len(users)} files, e.g. {', '.join(users[:3])}")
        return 1
    print(f"== DLLs: all found ({len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
