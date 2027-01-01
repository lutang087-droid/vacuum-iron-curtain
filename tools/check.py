"""Run the Godot regression suite on an isolated Linux copy of the project."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

SUITES = ("story_regression", "cole_regression", "ui_regression", "layout_regression", "shift_check", "audio_regression")


def main():
    if not sys.platform.startswith("linux"):
        sys.exit("Run on Linux to isolate Godot user data through XDG directories.")
    source = Path(__file__).resolve().parents[1]
    if not (source / "project.godot").is_file():
        sys.exit("Missing project.godot. Run this script inside the complete project.")
    engine = os.getenv("GODOT") or shutil.which("godot4") or shutil.which("godot")
    if not engine or not shutil.which(engine):
        sys.exit("Godot 4.8 required. Set GODOT to the executable path.")
    engine = str(Path(shutil.which(engine)).absolute())
    version = subprocess.check_output([engine, "--version"], text=True).strip()
    print("Godot", version, flush=True)
    if not version.startswith("4."):
        sys.exit("Use Godot 4.8.")
    with tempfile.TemporaryDirectory(prefix="vacuum-test-") as tmp:
        root = Path(tmp)
        work = root / "game"
        shutil.copytree(source, work, ignore=shutil.ignore_patterns(
            ".git", ".godot", "build", "dist", ".env*", "*.zip", "*.exe", "*.pck", "__pycache__"))
        for suite in ("import", *SUITES):
            env = os.environ.copy()
            for name in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                folder = root / suite / name
                folder.mkdir(parents=True)
                env[name] = str(folder)
            args = ["--import"] if suite == "import" else ["--script", "res://tests/" + suite + ".gd"]
            print("==", suite, "==", flush=True)
            try:
                result = subprocess.run([engine, "--headless", "--path", str(work), *args],
                                        cwd=work, env=env, stdout=subprocess.PIPE,
                                        stderr=subprocess.STDOUT, text=True, timeout=120)
            except subprocess.TimeoutExpired:
                sys.exit(suite + " timed out")
            log = result.stdout
            print(log, end="")
            if result.returncode or re.search(r"(?m)^(?:SCRIPT ERROR:|ERROR:|FAIL |STUCK )", log):
                sys.exit(suite + " failed")
            if suite != "import" and not re.search(r"(?m)^RESULT 0 failures\b", log):
                sys.exit(suite + " did not report success")
    print(f"All {len(SUITES)} regression suites passed.")


if __name__ == "__main__":
    main()
