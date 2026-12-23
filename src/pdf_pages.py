#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Page-level PDF tools: merge files, split a file, and keep / drop / rotate pages.

Pages are copied as they are (nothing is re-encoded), so quality never changes.
Every function writes to a temporary ".part" file first, so a cancelled run
never leaves a broken PDF behind.
"""
import os
import re

import pdf_compress  # noqa: F401  (puts the bundled pypdf on sys.path)
from pypdf import PdfReader, PdfWriter


def open_reader(path):
    reader = PdfReader(path)
    if reader.is_encrypted:
        try:
            ok = reader.decrypt("")
        except Exception:
            ok = 0
        if not ok:
            raise ValueError("الملف محمي بكلمة سر: %s" % os.path.basename(path))
    return reader


def unique_path(folder, stem, ext):
    """folder/stem.ext, or folder/stem-2.ext ... if that name is taken."""
    candidate = os.path.join(folder, stem + ext)
    i = 2
    while os.path.exists(candidate):
        candidate = os.path.join(folder, "%s-%d%s" % (stem, i, ext))
        i += 1
    return candidate


def write_pdf(writer, out_path):
    part = out_path + ".part"
    try:
        with open(part, "wb") as fh:
            writer.write(fh)
        os.replace(part, out_path)
    finally:
        if os.path.exists(part):
            os.remove(part)
    return out_path


def stem_of(path):
    return os.path.splitext(os.path.basename(path))[0]


# ---------------------------------------------------------------- merge


def merge(paths, progress=None):
    """Join the files in the given order. Returns the new file's path."""
    if len(paths) < 2:
        raise ValueError("الدمج يحتاج ملفين على الأقل")
    writer = PdfWriter()
    for done, path in enumerate(paths, 1):
        writer.append(open_reader(path), import_outline=True)
        if progress:
            progress(done, len(paths) + 1)
    out = unique_path(os.path.dirname(os.path.abspath(paths[0])), stem_of(paths[0]) + "-مدموج", ".pdf")
    write_pdf(writer, out)
    if progress:
        progress(len(paths) + 1, len(paths) + 1)
    return out


# ---------------------------------------------------------------- split

_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")


def ltr(text):
    """Wraps text in left-to-right isolate marks so '14-20' is not shown as '20-14' in Arabic."""
    return "\u2066%s\u2069" % text


def parse_ranges(text, page_count):
    """'1-3, 5, 8-10' -> [(1, 3), (5, 5), (8, 10)]  (1-based, inclusive)."""
    text = (text or "").translate(_DIGITS)
    text = re.sub(r"[،؛;\s]+", ",", text.replace("–", "-").replace("—", "-").replace("إلى", "-"))
    ranges = []
    for piece in [p for p in text.split(",") if p]:
        match = re.fullmatch(r"(\d+)(?:-(\d+))?", piece)
        if not match:
            raise ValueError("ما فهمت «%s». اكتب الصفحات مثل: %s" % (ltr(piece), ltr("1-3, 5, 8-10")))
        first = int(match.group(1))
        last = int(match.group(2) or first)
        if first > last:
            first, last = last, first
        if first < 1 or last > page_count:
            raise ValueError("النطاق «%s» خارج صفحات الملف (الملف فيه %d صفحة)" % (ltr(piece), page_count))
        ranges.append((first, last))
    if not ranges:
        raise ValueError("اكتب الصفحات المطلوبة، مثل: %s" % ltr("1-3, 5, 8-10"))
    return ranges


def split(path, mode, every=1, ranges_text="", progress=None):
    """Split one file into several, inside a new folder next to it.

    mode: "each" (one file per page), "every" (chunks of `every` pages),
          "ranges" (one file per range in `ranges_text`).
    Files are named "<name>-03" when each holds one page, otherwise "<name>-جزء 2".
    Returns (folder, [output paths], [(first, last) page of each output]).
    """
    reader = open_reader(path)
    count = len(reader.pages)
    if mode == "each":
        groups = [(n, n) for n in range(1, count + 1)]
    elif mode == "every":
        size = max(1, int(every))
        groups = [(n, min(n + size - 1, count)) for n in range(1, count + 1, size)]
    elif mode == "ranges":
        groups = parse_ranges(ranges_text, count)
    else:
        raise ValueError("unknown split mode: %s" % mode)
    if mode != "ranges" and len(groups) < 2:
        raise ValueError("الملف صفحة واحدة أو مجموعة واحدة، ما فيه شيء ينقسم")

    stem = stem_of(path)
    folder = unique_path(os.path.dirname(os.path.abspath(path)), stem + "-تقسيم", "")
    os.makedirs(folder)
    one_page_each = all(first == last for first, last in groups)
    width = len(str(count if one_page_each else len(groups)))
    outputs = []
    try:
        for done, (first, last) in enumerate(groups, 1):
            writer = PdfWriter()
            writer.append(reader, pages=list(range(first - 1, last)), import_outline=False)
            label = "%0*d" % (width, first) if one_page_each else "جزء %0*d" % (width, done)
            out = unique_path(folder, "%s-%s" % (stem, label), ".pdf")
            outputs.append(write_pdf(writer, out))
            if progress:
                progress(done, len(groups))
    except BaseException:
        # Do not leave a half-filled folder behind.
        for out in outputs:
            if os.path.exists(out):
                os.remove(out)
        if os.path.isdir(folder) and not os.listdir(folder):
            os.rmdir(folder)
        raise
    return folder, outputs, groups


# ---------------------------------------------------------------- keep / drop / rotate pages


def parse_keep(text, page_count):
    """'1,3r90,4' -> [(0, 0), (2, 90), (3, 0)]: pages to keep, in order, with extra rotation."""
    plan = []
    for piece in [p for p in (text or "").replace(" ", "").split(",") if p]:
        match = re.fullmatch(r"(\d+)(?:r(-?\d+))?", piece)
        if not match:
            raise ValueError("bad page spec: %s" % piece)
        number = int(match.group(1))
        rotation = int(match.group(2) or 0) % 360
        if number < 1 or number > page_count or rotation % 90:
            raise ValueError("bad page spec: %s" % piece)
        plan.append((number - 1, rotation))
    return plan


def organize(path, keep_text, progress=None):
    """Write a copy that contains only the listed pages, in that order. Returns the new path."""
    reader = open_reader(path)
    count = len(reader.pages)
    plan = parse_keep(keep_text, count)
    if not plan:
        raise ValueError("ما يمكن حذف كل الصفحات")
    if progress:
        progress(0, 2)
    writer = PdfWriter()
    writer.append(reader, pages=[index for index, _ in plan], import_outline=True)
    for page, (_, rotation) in zip(writer.pages, plan):
        if rotation:
            page.rotate(rotation)
    if progress:
        progress(1, 2)
    out = unique_path(os.path.dirname(os.path.abspath(path)), stem_of(path) + "-معدّل", ".pdf")
    write_pdf(writer, out)
    if progress:
        progress(2, 2)
    return out
