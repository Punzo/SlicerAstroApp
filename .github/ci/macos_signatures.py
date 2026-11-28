"""Check the code signature of every Mach-O file of a macOS application
bundle (on Apple silicon a file with an invalid signature is not loaded).

    python3 macos_signatures.py <bundle.app>
"""

import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

MAGIC = {b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf", b"\xfe\xed\xfa\xce",
         b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"}


def machos(root):
    for directory, _dirs, files in os.walk(root):
        for name in files:
            path = os.path.join(directory, name)
            if os.path.islink(path):
                continue
            try:
                with open(path, "rb") as handle:
                    if handle.read(4) in MAGIC:
                        yield path
            except OSError:
                pass


def verify(path):
    result = subprocess.run(["codesign", "--verify", "--strict", path], capture_output=True, text=True)
    return path, result.returncode, result.stderr.strip()


def main(bundle):
    paths = list(machos(bundle))
    with ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
        failures = [(path, error) for path, code, error in pool.map(verify, paths) if code != 0]
    print(f"macos_signatures: {len(paths)} Mach-O files, {len(failures)} with an invalid signature")
    for path, error in failures[:40]:
        print(f"  {os.path.relpath(path, bundle)}: {error}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
