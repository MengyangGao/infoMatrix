#!/usr/bin/env python3
"""Launch a freshly unpacked CI desktop build against a disposable library.

This is a startup check, not a substitute for interaction or signing tests.
Only the subprocess started here is stopped.
"""
import argparse
from contextlib import closing
import os
from pathlib import Path
import platform
import sqlite3
import subprocess
import tempfile
import time


def ready(path):
    if not path.is_file():
        return False
    try:
        with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=1)) as db:
            version = db.execute("PRAGMA user_version").fetchone()[0]
            tables = {t for t, in db.execute("SELECT name FROM sqlite_master")}
            return version == 5 and {"entries", "feeds", "entry_search"} <= tables
    except sqlite3.OperationalError:
        return False


def check(executable, directory):
    db = directory / "资料库 test.sqlite"
    env = dict(os.environ, INFOMATRIX_DB_PATH=str(db))
    env.pop("INFOMATRIX_FFI_LIB_PATH", None)
    args = [str(executable)]
    if platform.system() == "Darwin":
        args += ["-infomatrix.cloudkit.enabled", "NO"]
    process = subprocess.Popen(args, cwd=directory, env=env)
    try:
        deadline = time.monotonic() + 60
        while not ready(db):
            if process.poll() is not None:
                raise RuntimeError(f"Application exited at launch ({process.returncode})")
            if time.monotonic() > deadline:
                raise TimeoutError("Packaged app failed to initialize its own library")
            time.sleep(0.5)
        time.sleep(2)
        if process.poll() is not None:
            raise RuntimeError("Application exited after database initialization")
        print("Fresh launch and isolated SQLite schema OK:", executable.name)
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="InfoMatrix check ") as folder:
        check(args.executable.resolve(strict=True), Path(folder))
