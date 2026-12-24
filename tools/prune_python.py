#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Removes everything from a bundled Python that the Warraq engine never uses.

The engine only needs the interpreter, the standard library basics, pypdf and the
image codecs of Pillow. Dropping the rest (Tk, pip, docs, tests, the AVIF and
font libraries ...) takes the bundle from about 77 MB to about 30 MB.

Usage: prune_python.py <path to the copied python folder>
"""
import glob
import os
import shutil
import subprocess
import sys

REMOVE = [
    # not needed to run scripts
    "include", "share", "lib/pkgconfig", "lib/libpython3*.dylib",
    # Tcl/Tk and everything built on it
    "lib/tcl*", "lib/tk*", "lib/itcl*", "lib/thread*", "lib/libtcl*", "lib/libtk*",
    "lib/python3.*/tkinter", "lib/python3.*/idlelib", "lib/python3.*/turtledemo", "lib/python3.*/turtle.py",
    "lib/python3.*/lib-dynload/_tkinter*",
    # packaging, docs and tests
    "lib/python3.*/ensurepip", "lib/python3.*/site-packages/pip", "lib/python3.*/site-packages/pip-*",
    "lib/python3.*/lib2to3", "lib/python3.*/pydoc_data", "lib/python3.*/venv", "lib/python3.*/config-*",
    "lib/python3.*/test", "lib/python3.*/*/tests", "lib/python3.*/*/test",
    "lib/python3.*/lib-dynload/_test*", "lib/python3.*/lib-dynload/xx*", "lib/python3.*/lib-dynload/_ctypes_test*",
    # modules the engine never imports
    "lib/python3.*/sqlite3", "lib/python3.*/lib-dynload/_sqlite3*",
    "lib/python3.*/curses", "lib/python3.*/lib-dynload/_curses*", "lib/python3.*/lib-dynload/readline*",
    "lib/python3.*/lib-dynload/_dbm*", "lib/python3.*/lib-dynload/_gdbm*", "lib/python3.*/dbm",
    # Pillow features the engine never touches: AVIF, fonts, colour management, Tk, maths
    "lib/python3.*/site-packages/PIL/_avif*", "lib/python3.*/site-packages/PIL/_imagingft*",
    "lib/python3.*/site-packages/PIL/_imagingcms*", "lib/python3.*/site-packages/PIL/_imagingtk*",
    "lib/python3.*/site-packages/PIL/_imagingmath*", "lib/python3.*/site-packages/PIL/_imagingmorph*",
]
KEEP_IN_BIN = ("python3", "python3.12")


def remove(path):
    if os.path.islink(path) or os.path.isfile(path):
        os.remove(path)
    elif os.path.isdir(path):
        shutil.rmtree(path)


def linked_libraries(binary):
    """Names of the libraries a Mach-O file loads, as reported by otool."""
    out = subprocess.run(["otool", "-L", binary], capture_output=True, text=True).stdout
    return {os.path.basename(line.split(" (")[0].strip()) for line in out.splitlines()[1:] if line.strip()}


def drop_unused_pillow_libraries(root):
    """Pillow ships its codecs in PIL/.dylibs; keep only those still loaded by something."""
    for dylibs in glob.glob(os.path.join(root, "lib/python3.*/site-packages/PIL/.dylibs")):
        pil = os.path.dirname(dylibs)
        needed = set()
        queue = glob.glob(os.path.join(pil, "*.so"))
        while queue:
            for name in linked_libraries(queue.pop()):
                path = os.path.join(dylibs, name)
                if name not in needed and os.path.exists(path):
                    needed.add(name)
                    queue.append(path)
        for name in os.listdir(dylibs):
            if name not in needed:
                remove(os.path.join(dylibs, name))


def main():
    root = sys.argv[1]
    if not os.path.isfile(os.path.join(root, "bin", "python3.12")):
        sys.exit("not a Python folder: %s" % root)

    for pattern in REMOVE:
        for path in glob.glob(os.path.join(root, pattern)):
            remove(path)
    for name in os.listdir(os.path.join(root, "bin")):
        if name not in KEEP_IN_BIN:
            remove(os.path.join(root, "bin", name))
    for folder, subfolders, files in os.walk(root):
        for name in list(subfolders):
            if name == "__pycache__":
                shutil.rmtree(os.path.join(folder, name))
                subfolders.remove(name)
        for name in files:
            if name.endswith((".pyc", ".a")) or name.startswith(".ready-"):
                os.remove(os.path.join(folder, name))
    drop_unused_pillow_libraries(root)


if __name__ == "__main__":
    main()
