#!/usr/bin/env python3
import os
import signal
import subprocess
import threading
import time
from datetime import datetime, time as dtime
from pathlib import Path

SCRIPT = Path.home() / ".local" / "bin" / "yellow_overlay.py"
PYTHON = "/usr/bin/python3"
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
PAUSE_FILE = RUNTIME_DIR / "yellow_overlay.pause"
FORCE_FILE = RUNTIME_DIR / "yellow_overlay.force"
START = dtime(17, 0)  # 5:00 PM
END = dtime(6, 0)     # 6:00 AM

wake_event = threading.Event()
running = True
child = None

def in_window(now: dtime) -> bool:
    return now >= START or now < END

def stop_child() -> None:
    global child
    if child and child.poll() is None:
        child.terminate()
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()
    child = None

def on_stop(signum, frame) -> None:
    global running
    running = False
    wake_event.set()
    stop_child()

def on_wake(signum, frame) -> None:
    wake_event.set()

def main() -> None:
    global child
    signal.signal(signal.SIGTERM, on_stop)
    signal.signal(signal.SIGINT, on_stop)
    signal.signal(signal.SIGUSR1, on_wake)

    env = os.environ.copy()
    env["PYTHONUNBUFFERED"] = "1"

    while running:
        wake_event.clear()
        time.tzset()
        active = in_window(datetime.now().time())

        if active:
            # Entering scheduled window clears any daytime force flag
            if FORCE_FILE.exists():
                FORCE_FILE.unlink()
            should_run = not PAUSE_FILE.exists()
        else:
            # Outside scheduled window clears any nighttime pause flag
            if PAUSE_FILE.exists():
                PAUSE_FILE.unlink()
            should_run = FORCE_FILE.exists()

        if should_run and (child is None or child.poll() is not None):
            child = subprocess.Popen([PYTHON, str(SCRIPT)], cwd=str(SCRIPT.parent), env=env)
        elif not should_run and child is not None:
            stop_child()

        wake_event.wait(15)

if __name__ == "__main__":
    main()
