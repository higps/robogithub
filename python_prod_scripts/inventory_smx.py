import argparse
import json
import os
from pathlib import Path

PLUGIN_ROOT = Path(r"D:\Github\BalanceMod\addons\sourcemod\plugins\bmod\mannedmachines")
OUTPUT_FILENAME = "smx_manifest.json"


def raise_walk_error(error: OSError) -> None:
    raise error


def collect_smx_paths(root: Path) -> list[str]:
    paths = []
    for folder, _, filenames in os.walk(root, onerror=raise_walk_error):
        relative_folder = Path(folder).relative_to(root)
        paths.extend(
            (relative_folder / name).as_posix()
            for name in filenames
            if Path(name).suffix.lower() == ".smx"
        )
    return sorted(paths)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Write a JSON list of installed .smx paths relative to a plugin folder."
    )
    parser.add_argument(
        "root", nargs="?", type=Path, default=PLUGIN_ROOT,
        help="Production plugin folder or a local copy (default: %(default)s)",
    )
    parser.add_argument(
        "-o", "--output", type=Path, default=Path(OUTPUT_FILENAME),
        help="New manifest to write (default: %(default)s)",
    )
    args = parser.parse_args()

    try:
        paths = collect_smx_paths(args.root)
        with args.output.open("x", encoding="utf-8", newline="\n") as manifest:
            json.dump(paths, manifest, indent=2, ensure_ascii=False)
            manifest.write("\n")
    except OSError as error:
        parser.exit(1, f"{parser.prog}: {error}\n")

    print(f"Wrote {len(paths)} plugin paths to {args.output}")


if __name__ == "__main__":
    main()
