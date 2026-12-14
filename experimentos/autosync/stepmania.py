"""Use the pinned, compiled C++ AutoSync Song core. All times presented to Python are ms."""
import atexit
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from functools import lru_cache

ROOT = Path(__file__).resolve().parent

def _wslpath(path):
    path = path.resolve()
    return "/mnt/" + path.drive[0].lower() + "/" + "/".join(path.parts[1:])

@lru_cache(maxsize=1)
def _worker():
    folder = tempfile.TemporaryDirectory(prefix="stepmania-paired-")
    exe = Path(folder.name) / ("autosync.exe" if os.name == "nt" else "autosync")
    flags = ["-std=c++17", "-O2", "-fno-fast-math", "-ffp-contract=off"]
    source = ROOT / "stepmania_worker.cpp"
    compiler = shutil.which("g++") or shutil.which("clang++")
    if compiler:
        build = [compiler, *flags, str(source), "-o", str(exe)]
        launch = [str(exe)]
    elif os.name == "nt" and shutil.which("wsl.exe"):
        wsl = ["wsl.exe", "--exec"]
        build = [*wsl, "c++", *flags, _wslpath(source), "-o", _wslpath(exe)]
        launch = [*wsl, _wslpath(exe)]
    else:
        raise RuntimeError("A C++17 compiler (local or WSL default distribution) is required")
    subprocess.run(build, check=True, timeout=90)
    proc = subprocess.Popen(launch, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="ascii")
    def close():
        proc.stdin.close()
        try:
            proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        proc.stdout.close()
        folder.cleanup()
    atexit.register(close)
    return proc

def replay(events, initial=0):
    """Replay one ordered, isolated 4-lane tap chart. Independent fresh state per call.

    The i/lane/t/u fields are a trace ID, integer lane 0..3, nominal ms and observed
    press ms (or None). The C++ adapter rejects ambiguous or reordered presses.
    history contains accepted applications, including corrections whose mean is zero.
    """
    rows = []
    previous_t = -math.inf
    previous_i = -1
    if not math.isfinite(initial):
        raise ValueError("invalid initial offset")
    for event in events:
        i, lane, t, u = (event[key] for key in ("i", "lane", "t", "u"))
        if type(i) is not int or type(lane) is not int or not 0<=lane<4 or i<=previous_i:
            raise ValueError("invalid lane or non-increasing note identifier")
        if not math.isfinite(t) or t<=previous_t or (u is not None and not math.isfinite(u)):
            raise ValueError("non-finite timestamp, chord or unordered chart")
        previous_t,previous_i=t,i
        rows.append(f"{i} {lane} {t:.17g} {int(u is not None)} {(0 if u is None else u):.17g}")
    proc = _worker()
    proc.stdin.write(f"{len(rows)} {initial:.17g}\n" + "\n".join(rows) + "\n")
    proc.stdin.flush()
    line = proc.stdout.readline()
    if not line:
        raise RuntimeError(f"AutoSync worker exited: {proc.poll()}")
    result = json.loads(line)
    if "error" in result:
        raise ValueError(result["error"])
    return result
