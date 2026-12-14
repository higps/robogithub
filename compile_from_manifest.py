import argparse
import json
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent
MANIFEST_FILENAME = "smx_manifest.json"
OUTPUT_DIR = Path(r"D:\sourcemod-prod-build")
SPCOMP_PATH = Path(r"D:\sourcemod\addons\sourcemod\scripting\spcomp64.exe")
INCLUDE_DIRS = [REPO_ROOT / "include", Path(r"D:\sourcemod-custom-includes")]
# Non-recursive on purpose: cfg/april_bots holds older copies with the same names.
SOURCE_DIRS = [REPO_ROOT, REPO_ROOT / "attributes"]
COMPILER_FLAGS = ["-O2", "-v2"]


def index_sources(source_dirs: list[Path]) -> dict[str, Path]:
    sources: dict[str, Path] = {}
    for folder in source_dirs:
        for path in folder.glob("*.sp"):
            key = path.stem.lower()
            if key in sources:
                raise SystemExit(f"Duplicate source name '{path.stem}': {sources[key]} and {path}")
            sources[key] = path
    return sources


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Compile only the plugins listed in an .smx manifest, mirroring its folder layout."
    )
    parser.add_argument("manifest", nargs="?", type=Path, default=Path(MANIFEST_FILENAME),
                        help="Manifest from inventory_smx.py (default: %(default)s)")
    parser.add_argument("-o", "--output", type=Path, default=OUTPUT_DIR,
                        help="Output root (default: %(default)s)")
    args = parser.parse_args()

    if not SPCOMP_PATH.is_file():
        raise SystemExit(f"Compiler not found: {SPCOMP_PATH}")

    entries = json.loads(args.manifest.read_text(encoding="utf-8"))
    sources = index_sources(SOURCE_DIRS)
    include_args = [f"-i{folder}" for folder in INCLUDE_DIRS]

    compiled, skipped, failed = [], [], []
    for entry in entries:
        relative = Path(entry)
        source = sources.get(relative.stem.lower())
        if source is None:
            skipped.append(entry)
            continue

        target = args.output / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        command = [str(SPCOMP_PATH), str(source), f"-o{target}", *include_args, *COMPILER_FLAGS]
        result = subprocess.run(command, capture_output=True, text=True, cwd=REPO_ROOT)
        if result.returncode != 0:
            failed.append(entry)
            print(f"FAIL {entry}\n{result.stdout}{result.stderr}")
        else:
            compiled.append(entry)
            print(f"OK   {entry}")

    print(f"\nCompiled {len(compiled)}, skipped {len(skipped)} (no source in repo), failed {len(failed)}")
    if skipped:
        print("Skipped:\n  " + "\n  ".join(skipped))
    if failed:
        print("Failed:\n  " + "\n  ".join(failed))
        sys.exit(1)


if __name__ == "__main__":
    main()
