#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Word / PowerPoint / Excel -> PDF, and PDF -> Word, by running LibreOffice in the background.

LibreOffice is not bundled: it must be installed on the Mac (it is free). It runs
without a window and with its own settings folder, so it never disturbs a copy
the user already has open.
"""
import os
import shutil
import subprocess
import tempfile

from pdf_pages import stem_of, unique_path

SOFFICE_PATHS = (
    "/Applications/LibreOffice.app/Contents/MacOS/soffice",
    os.path.expanduser("~/Applications/LibreOffice.app/Contents/MacOS/soffice"),
)
PROFILE_DIR = os.path.expanduser("~/Library/Caches/app.pdfcompress.mac/libreoffice")
TIMEOUT_SECONDS = 300

OFFICE_EXTENSIONS = {".docx", ".doc", ".rtf", ".odt", ".pptx", ".ppt", ".xlsx", ".xls"}


def find_soffice():
    for path in SOFFICE_PATHS:
        if os.path.exists(path):
            return path
    return None


def _run_libreoffice(source, target, out_dir):
    """target: "pdf" or "docx". Returns the produced file inside out_dir, or None."""
    soffice = find_soffice()
    if soffice is None:
        raise ValueError("التحويل يحتاج برنامج LibreOffice المجاني مثبّتاً على الجهاز")
    command = [soffice, "-env:UserInstallation=file://" + PROFILE_DIR, "--headless", "--norestore"]
    if target == "docx":
        command += ["--infilter=writer_pdf_import", "--convert-to", "docx:MS Word 2007 XML"]
    else:
        command += ["--convert-to", "pdf"]
    command += ["--outdir", out_dir, source]

    process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        process.wait(timeout=TIMEOUT_SECONDS)
    except subprocess.TimeoutExpired:
        raise ValueError("التحويل أخذ وقتاً طويلاً وتوقّف")
    finally:
        if process.poll() is None:  # cancelled or timed out: do not leave LibreOffice running
            process.kill()
            process.wait()
    produced = [name for name in os.listdir(out_dir) if name.lower().endswith("." + target)]
    return os.path.join(out_dir, produced[0]) if produced else None


def convert(paths, target, progress=None):
    """Convert each file; the result lands next to its source. Returns (outputs, failed names)."""
    if target not in ("pdf", "docx"):
        raise ValueError("unknown target: %s" % target)
    os.makedirs(PROFILE_DIR, exist_ok=True)
    outputs, failed = [], []
    for done, path in enumerate(paths):
        if progress:
            progress(done, len(paths))
        work = tempfile.mkdtemp(prefix="pdftools-")
        try:
            produced = _run_libreoffice(os.path.abspath(path), target, work)
            if produced is None or os.path.getsize(produced) == 0:
                failed.append(os.path.basename(path))
                continue
            final = unique_path(os.path.dirname(os.path.abspath(path)), stem_of(path), "." + target)
            shutil.move(produced, final)
            outputs.append(final)
        finally:
            shutil.rmtree(work, ignore_errors=True)
    if progress:
        progress(len(paths), len(paths))
    if not outputs:
        raise ValueError("تعذّر تحويل الملف" if len(paths) == 1 else "تعذّر تحويل الملفات")
    return outputs, failed
