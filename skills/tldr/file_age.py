"""Print the age of a local file's modification time."""

import argparse
from pathlib import Path
import time

UNITS = (
    (365 * 86400, "year"),
    (86400, "day"),
    (3600, "hour"),
    (60, "minute"),
    (1, "second"),
)


def format_age(elapsed):
    if elapsed < 0:
        return "unavailable (file modification time is in the future)"
    for seconds, unit in UNITS:
        if elapsed >= seconds or seconds == 1:
            count = int(elapsed // seconds)
            label = unit if count == 1 else unit + "s"
            return f"{count} {label} ago"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    file = parser.parse_args().file
    try:
        modified_at = file.stat().st_mtime
    except OSError:
        print("unavailable (file modification time could not be read)")
        return
    print(format_age(time.time() - modified_at))


if __name__ == "__main__":
    main()
