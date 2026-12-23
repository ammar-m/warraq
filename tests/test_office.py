#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Checks Word -> PDF and PDF -> Word through LibreOffice. Skipped when LibreOffice is not installed.

Run:  /usr/bin/python3 -B tests/test_office.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

import pdf_compress  # noqa: E402,F401  (puts the bundled pypdf on sys.path)
import pdf_office  # noqa: E402
from pypdf import PdfReader  # noqa: E402


def main():
    if pdf_office.find_soffice() is None:
        print("SKIPPED: LibreOffice is not installed")
        return
    work = tempfile.mkdtemp(prefix="pdfoffice-test-")
    try:
        html = os.path.join(work, "source.html")
        with open(html, "w", encoding="utf-8") as fh:
            fh.write('<html><head><meta charset="utf-8"></head><body><h1>Quarterly Report</h1>'
                     '<p dir="rtl">هذا مستند تجريبي</p></body></html>')
        docx = os.path.join(work, "report.docx")
        subprocess.run(["/usr/bin/textutil", "-convert", "docx", html, "-output", docx], check=True)

        # Word -> PDF
        outputs, failed = pdf_office.convert([docx], "pdf")
        assert failed == [] and outputs == [os.path.join(work, "report.pdf")], (outputs, failed)
        text = PdfReader(outputs[0]).pages[0].extract_text()
        assert "Quarterly Report" in text, text
        # a second run must not overwrite the first result
        again, _ = pdf_office.convert([docx], "pdf")
        assert os.path.basename(again[0]) == "report-2.pdf"
        print("word -> pdf ok")

        # PDF -> Word
        outputs, failed = pdf_office.convert([outputs[0]], "docx")
        assert failed == [] and os.path.basename(outputs[0]) == "report-2.docx", outputs  # report.docx is the source
        with zipfile.ZipFile(outputs[0]) as archive:
            body = archive.read("word/document.xml").decode("utf-8")
        assert "Quarterly Report" in body and "مستند" in body
        print("pdf -> word ok")

        # a file that cannot be converted is reported, not silently dropped
        try:
            pdf_office.convert([os.path.join(work, "missing.docx")], "pdf")
        except ValueError:
            pass
        else:
            raise AssertionError("a missing file should fail")
        outputs, failed = pdf_office.convert([docx, os.path.join(work, "missing.docx")], "pdf")
        assert len(outputs) == 1 and failed == ["missing.docx"], (outputs, failed)
        assert not [n for n in os.listdir(tempfile.gettempdir()) if n.startswith("pdftools-")], "temp folder left behind"
        print("ALL PASSED")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
