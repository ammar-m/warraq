#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Checks merge, split and keep/drop/rotate on small generated PDFs.

Run:  /usr/bin/python3 -B tests/test_pages.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

import pdf_pages  # noqa: E402
from pypdf import PdfReader, PdfWriter  # noqa: E402
from pypdf.generic import DictionaryObject, NameObject, StreamObject  # noqa: E402


def make_pdf(path, label, pages):
    """A text-only PDF whose pages read 'label-1', 'label-2', ..."""
    writer = PdfWriter()
    font = DictionaryObject(
        {
            NameObject("/Type"): NameObject("/Font"),
            NameObject("/Subtype"): NameObject("/Type1"),
            NameObject("/BaseFont"): NameObject("/Helvetica"),
        }
    )
    for number in range(1, pages + 1):
        page = writer.add_blank_page(595, 842)
        content = StreamObject()
        content._data = ("BT /F1 40 Tf 80 700 Td (%s-%d) Tj ET" % (label, number)).encode()
        page[NameObject("/Contents")] = writer._add_object(content)
        page[NameObject("/Resources")] = DictionaryObject({NameObject("/Font"): DictionaryObject({NameObject("/F1"): font})})
    with open(path, "wb") as fh:
        writer.write(fh)


def texts(path):
    return [page.extract_text().strip() for page in PdfReader(path).pages]


def expect_error(function, *args):
    try:
        function(*args)
    except ValueError:
        return
    raise AssertionError("%s%r should have been refused" % (function.__name__, args))


def main():
    work = tempfile.mkdtemp(prefix="pdfpages-test-")
    try:
        a = os.path.join(work, "a.pdf")
        b = os.path.join(work, "b.pdf")
        make_pdf(a, "A", 5)
        make_pdf(b, "B", 2)

        # merge keeps the order it was given
        merged = pdf_pages.merge([b, a])
        assert texts(merged) == ["B-1", "B-2", "A-1", "A-2", "A-3", "A-4", "A-5"], texts(merged)
        assert os.path.basename(merged) == "b-مدموج.pdf"
        assert os.path.basename(pdf_pages.merge([b, a])) == "b-مدموج-2.pdf"  # never overwrites
        expect_error(pdf_pages.merge, [a])
        print("merge ok")

        # split: one file per page
        folder, outs, ranges = pdf_pages.split(a, "each")
        assert [texts(o) for o in outs] == [["A-1"], ["A-2"], ["A-3"], ["A-4"], ["A-5"]]
        assert os.path.basename(outs[2]) == "a-3.pdf" and ranges[2] == (3, 3)
        assert os.path.basename(folder) == "a-تقسيم" and sorted(os.listdir(folder)) == [os.path.basename(o) for o in outs]
        # split: every 2 pages
        _, outs, ranges = pdf_pages.split(a, "every", every=2)
        assert [texts(o) for o in outs] == [["A-1", "A-2"], ["A-3", "A-4"], ["A-5"]]
        assert os.path.basename(outs[1]) == "a-جزء 2.pdf" and ranges == [(1, 2), (3, 4), (5, 5)]
        # split: ranges, with Arabic digits and separators
        _, outs, _ = pdf_pages.split(a, "ranges", ranges_text="1-2، ٤ ,5-3")
        assert [texts(o) for o in outs] == [["A-1", "A-2"], ["A-4"], ["A-3", "A-4", "A-5"]]
        expect_error(pdf_pages.split, a, "ranges", 1, "2-9")
        expect_error(pdf_pages.split, a, "ranges", 1, "abc")
        expect_error(pdf_pages.split, a, "ranges", 1, "")
        assert not [n for n in os.listdir(work) if n.startswith("a-تقسيم-4")], "a failed split left a folder behind"
        print("split ok")

        # keep / drop / rotate
        edited = pdf_pages.organize(a, "1,3r90,5")
        assert texts(edited) == ["A-1", "A-3", "A-5"]
        rotations = [page.get("/Rotate", 0) for page in PdfReader(edited).pages]
        assert rotations == [0, 90, 0], rotations
        assert texts(a) == ["A-1", "A-2", "A-3", "A-4", "A-5"], "the original must not change"
        expect_error(pdf_pages.organize, a, "")
        expect_error(pdf_pages.organize, a, "9")
        print("pages ok")

        # the command line the app uses
        out = subprocess.run(
            ["/usr/bin/python3", "-B", "-W", "ignore", os.path.join(ROOT, "src", "engine.py"), "merge", a, b],
            capture_output=True, text=True, check=True,
        ).stdout
        events = [json.loads(line) for line in out.splitlines()]
        assert events[-1]["event"] == "result" and len(texts(events[-1]["outputs"][0])) == 7, events
        out = subprocess.run(
            ["/usr/bin/python3", "-B", "-W", "ignore", os.path.join(ROOT, "src", "engine.py"), "split", "--mode", "ranges", "--ranges", "7", a],
            capture_output=True, text=True, check=True,
        ).stdout
        assert json.loads(out.splitlines()[-1])["event"] == "error"
        assert not [n for n in os.listdir(work) if n.endswith(".part")]
        print("engine ok")
        print("ALL PASSED")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
