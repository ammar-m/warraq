#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Command-line entry the app runs. Every tool prints one JSON object per line.

    engine.py compress --level medium a.pdf b.pdf
    engine.py merge a.pdf b.pdf c.pdf
    engine.py split --mode each|every|ranges [--every 2] [--ranges "1-3,5"] a.pdf
    engine.py pages --keep "1,3r90,4" a.pdf
    engine.py office --to pdf|docx a.docx b.pptx      (needs LibreOffice installed)
    engine.py images a.jpg b.png c.heic               (one PDF, one image per page)

compress reports per file:  start / progress / done / unchanged / error  (each with "index").
The other tools report:     progress {done,total}  then  result {outputs,[folder],[ranges],[failed]}  or  error {message}.
"""
import argparse
import json
import signal
import sys
import time

import pdf_compress
import pdf_images
import pdf_office
import pdf_pages


def emit(**event):
    sys.stdout.write(json.dumps(event) + "\n")
    sys.stdout.flush()


def throttled_progress():
    last = [0.0]

    def progress(done, total):
        now = time.time()
        if done in (0, total) or now - last[0] >= 0.05:
            last[0] = now
            emit(event="progress", done=done, total=total)

    return progress


def _stop(signum, frame):
    raise SystemExit(143)  # unwinds through the finally blocks so no .part file is left


def main():
    parser = argparse.ArgumentParser(description="PDF tools engine")
    tools = parser.add_subparsers(dest="tool", required=True)

    p = tools.add_parser("compress")
    p.add_argument("--level", choices=sorted(pdf_compress.LEVELS), default="medium")
    p.add_argument("files", nargs="+")

    p = tools.add_parser("merge")
    p.add_argument("files", nargs="+")

    p = tools.add_parser("split")
    p.add_argument("--mode", choices=["each", "every", "ranges"], default="each")
    p.add_argument("--every", type=int, default=2)
    p.add_argument("--ranges", default="")
    p.add_argument("file")

    p = tools.add_parser("pages")
    p.add_argument("--keep", required=True)
    p.add_argument("file")

    p = tools.add_parser("office")
    p.add_argument("--to", choices=["pdf", "docx"], required=True)
    p.add_argument("files", nargs="+")

    p = tools.add_parser("images")
    p.add_argument("files", nargs="+")

    args = parser.parse_args()
    signal.signal(signal.SIGTERM, _stop)

    if args.tool == "compress":
        return pdf_compress.run_json(args.files, args.level)

    try:
        if args.tool == "merge":
            emit(event="result", outputs=[pdf_pages.merge(args.files, throttled_progress())])
        elif args.tool == "split":
            folder, outputs, ranges = pdf_pages.split(args.file, args.mode, args.every, args.ranges, throttled_progress())
            emit(event="result", outputs=outputs, folder=folder, ranges=[list(r) for r in ranges])
        elif args.tool == "pages":
            emit(event="result", outputs=[pdf_pages.organize(args.file, args.keep, throttled_progress())])
        elif args.tool == "images":
            emit(event="result", outputs=[pdf_images.images_to_pdf(args.files, throttled_progress())])
        elif args.tool == "office":
            outputs, failed = pdf_office.convert(args.files, args.to, throttled_progress())
            emit(event="result", outputs=outputs, failed=failed)
    except Exception as exc:
        emit(event="error", message=str(exc) or exc.__class__.__name__)
    return 0


if __name__ == "__main__":
    sys.exit(main())
