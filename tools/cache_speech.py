"""Pack the existing voice takes offline. Standard library only, no synthesis."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from http.client import HTTPSConnection
from pathlib import Path
import json
import os
import re
import tempfile

BASE = Path(__file__).resolve().parents[1]
HOST = "platform.r2.fish.audio"
MAX_BYTES = 2_100_000
PATTERN = re.compile(r"\d{4}-\d{2}-\d{2}/[0-9a-f]{32}\.mp3")


def is_mp3(data):
    """Check for consecutive Layer III frames, skipping an optional ID3v2 tag."""
    if len(data) < 128 or len(data) > MAX_BYTES:
        return False
    pos = 0
    if data.startswith(b"ID3"):
        pos = 10 + sum((n & 127) << shift for n, shift in zip(data[6:10], (21, 14, 7, 0)))
    for _ in range(3):
        if pos + 4 > len(data):
            return False
        b0, b1, b2, _ = data[pos:pos + 4]
        version = (b1 >> 3) & 3
        if b0 != 255 or b1 & 0xE6 != 0xE2 or version == 1:
            return False
        rates = [44100, 48000, 32000, 0]
        hz = rates[(b2 >> 2) & 3] // (1 << (3 - version if version else 2))
        kbps = ([0,32,40,48,56,64,80,96,112,128,160,192,224,256,320,0] if version == 3
                else [0,8,16,24,32,40,48,56,64,80,96,112,128,144,160,0])[b2 >> 4]
        if not hz or not kbps:
            return False
        pos += (144000 if version == 3 else 72000) * kbps // hz + ((b2 >> 1) & 1)
    return pos <= len(data)


def cache(folder, key, tail, verify_only):
    if not PATTERN.fullmatch(tail):
        return key, "bad path"
    target = folder / tail.split("/")[1]
    if target.exists():
        if target.stat().st_size <= MAX_BYTES and is_mp3(target.read_bytes()):
            return key, "local"
        return key, "invalid existing file, move it aside to repair"
    if verify_only:
        return key, "missing"
    client = HTTPSConnection(HOST, timeout=18)
    tmp = None
    try:
        client.request("GET", "/tasks/" + tail)
        response = client.getresponse()
        if response.status != 200:
            return key, "HTTP %d" % response.status
        body = response.read(MAX_BYTES + 1)
        if not is_mp3(body):
            return key, "invalid response"
        with tempfile.NamedTemporaryFile(dir=folder, delete=False, suffix=".part") as f:
            tmp = Path(f.name)
            f.write(body)
        os.replace(tmp, target)
        return key, "saved"
    except Exception as exc:
        return key, type(exc).__name__
    finally:
        client.close()
        if tmp:
            tmp.unlink(missing_ok=True)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--directory", type=Path, default=BASE / "audio/speech")
    cli.add_argument("--verify-only", action="store_true", help="Never contact the server.")
    args = cli.parse_args()
    catalog = json.loads((BASE / "data/voices.json").read_text(encoding="utf-8"))["lines"]
    if not args.verify_only:
        args.directory.mkdir(parents=True, exist_ok=True)
    jobs = list(catalog.items())
    bad = 0
    with ThreadPoolExecutor(max_workers=3) as pool:
        for start in range(0, len(jobs), 6):
            batch = jobs[start:start + 6]
            results = pool.map(lambda item: cache(args.directory, item[0], item[1]["file"],
                                                   args.verify_only), batch)
            failed = 0
            for key, status in results:
                print(key, status, flush=True)
                failed += status not in ("local", "saved")
            bad += failed
            if not args.verify_only and failed == 6:
                print("Six failures, stopped. Check the network and run again.")
                return 1
    print("%d/%d ready" % (len(jobs) - bad, len(jobs)))
    return int(bool(bad))


if __name__ == "__main__":
    raise SystemExit(main())
