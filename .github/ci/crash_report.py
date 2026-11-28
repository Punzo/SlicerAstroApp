"""Summary of a macOS crash report (.ips): termination reason, abort message
and the stack of the crashed thread.

    python3 crash_report.py <report.ips>
"""

import json
import sys


def main(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        header = f.readline()
        body = f.read()
    try:
        report = json.loads(body)
    except ValueError:
        # not the JSON format (older reports): the beginning as it is
        print(header + body[:6000])
        return
    print(json.loads(header).get("app_name", ""), report.get("procPath", ""))
    for key in ("exception", "termination", "asi", "lastExceptionBacktrace"):
        if key in report:
            print(f"{key}: {json.dumps(report[key])[:3000]}")
    images = report.get("usedImages", [])
    threads = report.get("threads", [])
    index = report.get("faultingThread", 0)
    if index < len(threads):
        print(f"thread {index}:")
        for frame in threads[index].get("frames", [])[:40]:
            image = frame.get("imageIndex", -1)
            name = images[image].get("name", "?") if 0 <= image < len(images) else "?"
            print(f"  {name:40} {frame.get('symbol', hex(frame.get('imageOffset', 0)))}")


if __name__ == "__main__":
    main(sys.argv[1])
