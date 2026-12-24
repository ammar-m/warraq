#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Shrink a PDF by recompressing the images inside it.

Text, vectors, links and fonts are left untouched; only raster images are
downscaled to a target resolution and re-encoded. An image is replaced only
when the new version is clearly smaller, so the tool never makes a file worse.

Usage:
    python3 pdf_compress.py [--level light|medium|strong] file.pdf [more.pdf ...]
"""
import argparse
import collections
import io
import json
import os
import signal
import sys
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
# Inside the app bundle pypdf sits in ./lib; in the repo it sits in ../vendor.
for _libdir in (os.path.join(HERE, "lib"), os.path.join(os.path.dirname(HERE), "vendor")):
    if os.path.isdir(_libdir):
        sys.path.insert(0, _libdir)

try:
    from PIL import Image
except ImportError:
    sys.exit("مكتبة الصور Pillow غير مثبّتة. ثبّتها بالأمر: python3 -m pip install --user pillow")

try:
    from pypdf import PdfReader, PdfWriter
    from pypdf.generic import ArrayObject, IndirectObject, NameObject, NumberObject
except ImportError:
    sys.exit("مكتبة pypdf غير موجودة بجانب البرنامج (مجلد lib).")

Image.MAX_IMAGE_PIXELS = None  # scanned pages can be huge; they are the user's own files

# dpi: resolution images are reduced to (measured against the page size)
# quality: JPEG quality
LEVELS = {
    "light": {"dpi": 200, "quality": 85, "label": "خفيف"},
    "medium": {"dpi": 150, "quality": 72, "label": "متوسط"},
    "strong": {"dpi": 100, "quality": 55, "label": "قوي"},
    "extreme": {"dpi": 72, "quality": 40, "label": "أقصى"},
}
# (dpi, quality) steps tried, best quality first, when the user asks for a maximum file size.
TARGET_LADDER = [(200, 85), (150, 75), (130, 68), (110, 60), (96, 52), (84, 45), (72, 38), (60, 32), (50, 26), (40, 20)]
SUFFIX = "-مضغوط"
MIN_GAIN = 0.90  # keep a new image only if it is under 90% of the old size
MIN_BYTES = 4096  # images smaller than this are not worth touching
FLAT_RATIO = 0.10  # lossless image stored under 10% of its raw size = flat graphic
UNSUPPORTED_FILTERS = {"/JBIG2Decode", "/CCITTFaxDecode", "/JPXDecode", "/Crypt"}


def human(n):
    n = float(n)
    for unit in ("بايت", "ك.ب", "م.ب", "ج.ب"):
        if n < 1024 or unit == "ج.ب":
            return ("%d %s" % (n, unit)) if unit == "بايت" else ("%.1f %s" % (n, unit))
        n /= 1024.0


def resolve(obj):
    return obj.get_object() if obj is not None else None


def filter_names(stream):
    f = resolve(stream.get("/Filter"))
    if f is None:
        return []
    if isinstance(f, ArrayObject):
        return [str(resolve(x)) for x in f]
    return [str(f)]


def colorspace_kind(cs):
    """Classify a colour space as 'rgb', 'gray', ('indexed', base, hival, lookup) or None."""
    cs = resolve(cs)
    if cs is None:
        return None
    if isinstance(cs, ArrayObject):
        if not cs:
            return None
        name = str(resolve(cs[0]))
        if name == "/ICCBased" and len(cs) > 1:
            n = resolve(cs[1]).get("/N")
            return {1: "gray", 3: "rgb"}.get(int(n)) if n is not None else None
        if name == "/CalRGB":
            return "rgb"
        if name == "/CalGray":
            return "gray"
        if name == "/Indexed" and len(cs) == 4:
            base = colorspace_kind(cs[1])
            if base not in ("rgb", "gray"):
                return None
            lookup = resolve(cs[3])
            if hasattr(lookup, "get_data"):
                lookup = lookup.get_data()
            elif hasattr(lookup, "original_bytes"):
                lookup = lookup.original_bytes
            elif isinstance(lookup, str):
                lookup = lookup.encode("latin-1")
            if not isinstance(lookup, (bytes, bytearray)):
                return None
            return ("indexed", base, int(resolve(cs[2])), bytes(lookup))
        return None
    name = str(cs)
    if name in ("/DeviceRGB", "/RGB"):
        return "rgb"
    if name in ("/DeviceGray", "/G"):
        return "gray"
    return None


def decode_image(stream):
    """Return (PIL image in L or RGB, is_jpeg, keep_colorspace) or None if unsupported."""
    filters = filter_names(stream)
    if any(f in UNSUPPORTED_FILTERS for f in filters):
        return None
    if resolve(stream.get("/ImageMask")):
        return None
    if "/Decode" in stream or isinstance(resolve(stream.get("/Mask")), ArrayObject):
        return None
    width = int(resolve(stream["/Width"]))
    height = int(resolve(stream["/Height"]))
    bpc = int(resolve(stream.get("/BitsPerComponent", 8)))
    kind = colorspace_kind(stream.get("/ColorSpace"))
    if kind is None or bpc != 8 or width < 1 or height < 1:
        return None

    data = stream.get_data()
    if filters and filters[-1] in ("/DCTDecode", "/DCT"):
        if kind not in ("rgb", "gray"):
            return None
        img = Image.open(io.BytesIO(data))
        img.load()
        if img.mode == "RGB" and kind == "rgb":
            return img, True, True
        if img.mode == "L" and kind == "gray":
            return img, True, True
        return None  # CMYK / mismatched JPEGs are left alone

    if kind == "rgb":
        if len(data) < width * height * 3:
            return None
        return Image.frombytes("RGB", (width, height), bytes(data[: width * height * 3])), False, True
    if kind == "gray":
        if len(data) < width * height:
            return None
        return Image.frombytes("L", (width, height), bytes(data[: width * height])), False, True

    _, base, hival, lookup = kind
    if len(data) < width * height:
        return None
    img = Image.frombytes("P", (width, height), bytes(data[: width * height]))
    n = min(hival + 1, 256)
    if base == "rgb":
        palette = lookup[: n * 3]
    else:
        palette = b"".join(bytes((v, v, v)) for v in lookup[:n])
    img.putpalette(palette + b"\0" * (768 - len(palette)))
    return img.convert("RGB" if base == "rgb" else "L"), False, False


def set_stream(stream, data, filter_name, img, keep_colorspace):
    stream._data = data
    if hasattr(stream, "decoded_self"):
        stream.decoded_self = None
    stream[NameObject("/Filter")] = NameObject(filter_name)
    stream[NameObject("/Width")] = NumberObject(img.width)
    stream[NameObject("/Height")] = NumberObject(img.height)
    stream[NameObject("/BitsPerComponent")] = NumberObject(8)
    if not keep_colorspace:
        stream[NameObject("/ColorSpace")] = NameObject("/DeviceRGB" if img.mode == "RGB" else "/DeviceGray")
    for key in ("/DecodeParms", "/DP", "/F", "/FFilter", "/FDecodeParms"):
        if key in stream:
            del stream[key]


def recompress(stream, max_side, quality, lossless_only, gray=False):
    """Try to shrink one image stream in place. Returns bytes saved (0 if left alone)."""
    old_size = len(stream._data)
    if old_size < MIN_BYTES:
        return 0
    decoded = decode_image(stream)
    if decoded is None:
        return 0
    img, was_jpeg, keep_cs = decoded

    # Logos, screenshots and line art compress very well losslessly; JPEG would
    # only add smudges around their edges, so those stay lossless.
    if not was_jpeg and old_size < FLAT_RATIO * img.width * img.height * len(img.getbands()):
        lossless_only = True

    made_gray = False
    if gray and img.mode == "RGB":
        img = img.convert("L")  # one channel instead of three
        keep_cs = False
        made_gray = True

    longest = max(img.size)
    if longest > max_side:
        scale = max_side / float(longest)
        size = (max(1, int(round(img.width * scale))), max(1, int(round(img.height * scale))))
        img = img.resize(size, Image.LANCZOS)
    elif lossless_only and not made_gray:
        return 0

    candidates = []
    if not lossless_only:
        buf = io.BytesIO()
        img.save(buf, "JPEG", quality=quality, optimize=True)
        candidates.append((buf.tell(), "/DCTDecode", buf.getvalue()))
    if not was_jpeg or lossless_only:
        flat = zlib.compress(img.tobytes(), 9)
        candidates.append((len(flat), "/FlateDecode", flat))
    new_size, filter_name, data = min(candidates)
    if new_size >= old_size * MIN_GAIN:
        return 0
    set_stream(stream, data, filter_name, img, keep_cs)
    return old_size - new_size


def collect_images(writer):
    """Map image object id -> longest page side (points) of the pages that use it."""
    usage = {}
    longest_page = 0.0

    def walk(resources, page_side, seen):
        resources = resolve(resources)
        if resources is None:
            return
        xobjects = resolve(resources.get("/XObject"))
        if xobjects is None:
            return
        for ref in xobjects.values():
            if not isinstance(ref, IndirectObject):
                continue
            obj = resolve(ref)
            if obj is None or ref.idnum in seen:
                continue
            seen.add(ref.idnum)
            subtype = obj.get("/Subtype")
            if subtype == "/Image":
                usage[ref.idnum] = max(usage.get(ref.idnum, 0.0), page_side)
            elif subtype == "/Form":
                walk(obj.get("/Resources"), page_side, seen)

    for page in writer.pages:
        try:
            box = page.mediabox
            unit = float(page.get("/UserUnit", 1) or 1)
            side = max(abs(float(box.width)), abs(float(box.height))) * unit
        except Exception:
            side = 842.0
        longest_page = max(longest_page, side)
        try:
            walk(page.get("/Resources"), side, set())
        except Exception:
            pass
    return usage, (longest_page or 842.0)


def unique_output(path):
    root, ext = os.path.splitext(path)
    candidate = root + SUFFIX + (ext or ".pdf")
    i = 2
    while os.path.exists(candidate):
        candidate = "%s%s-%d%s" % (root, SUFFIX, i, ext or ".pdf")
        i += 1
    return candidate


Result = collections.namedtuple("Result", "out old new changed total reached")
# out:     path of the new file, or None when nothing was written
# reached: None in level mode; in size mode, whether the file is now at or under the size asked for


def _compress(path, dpi, quality, gray=False, progress=None):
    """One compression pass, in memory. Returns (pdf bytes or None, images_changed, images_total)."""
    reader = PdfReader(path)
    if reader.is_encrypted:
        try:
            ok = reader.decrypt("")
        except Exception:
            ok = 0
        if not ok:
            raise ValueError("الملف محمي بكلمة سر")
    writer = PdfWriter(clone_from=reader)
    usage, longest_page = collect_images(writer)

    images = {}
    soft_masks = set()
    for idx, obj in enumerate(writer._objects):
        if obj is None or not hasattr(obj, "_data") or not hasattr(obj, "get"):
            continue
        if obj.get("/Subtype") != "/Image":
            continue
        images[idx + 1] = obj
        mask = obj.get("/SMask")
        if isinstance(mask, IndirectObject):
            soft_masks.add(mask.idnum)

    if progress:
        progress(0, len(images))
    changed = 0
    for done, (idnum, obj) in enumerate(images.items(), 1):
        page_side = usage.get(idnum, longest_page)
        max_side = max(64, int(page_side / 72.0 * dpi))
        is_mask = idnum in soft_masks
        try:
            smask = resolve(obj.get("/SMask"))
            if (is_mask and "/Matte" in obj) or (smask is not None and "/Matte" in smask):
                saved = 0
            else:
                saved = recompress(obj, max_side, quality, lossless_only=is_mask, gray=gray and not is_mask)
            if saved > 0 and not is_mask:
                changed += 1
        except Exception:
            pass  # leave any image we cannot handle exactly as it was
        if progress:
            progress(done, len(images))

    total = len([i for i in images if i not in soft_masks])
    if changed == 0:
        return None, 0, total
    try:
        writer.compress_identical_objects(remove_duplicates=True, remove_unreferenced=True)
    except Exception:
        pass
    buffer = io.BytesIO()
    writer.write(buffer)
    return buffer.getvalue(), changed, total


def _fit_to_size(path, target_bytes, gray, progress):
    """Find the best-quality step of TARGET_LADDER whose result fits in target_bytes.

    Returns (pdf bytes or None, changed, total, reached). When no step fits, the
    smallest result found is returned with reached=False.
    """
    max_passes = len(TARGET_LADDER).bit_length()
    passes = [0]

    def attempt(index):
        offset = passes[0]
        passes[0] += 1

        def sub_progress(done, total):
            progress(offset * total + done if done < total else (offset + 1) * total, max_passes * max(total, 1))

        dpi, quality = TARGET_LADDER[index]
        return _compress(path, dpi, quality, gray, sub_progress if progress else None)

    low, high = 0, len(TARGET_LADDER) - 1
    fits = smallest = None
    total = 0
    while low <= high:  # sizes shrink as the index grows, so a binary search finds the first that fits
        middle = (low + high) // 2
        data, changed, total = attempt(middle)
        if data is not None and len(data) <= target_bytes:
            fits = (data, changed, total)
            high = middle - 1
        else:
            if data is not None and (smallest is None or len(data) < len(smallest[0])):
                smallest = (data, changed, total)
            low = middle + 1
    if progress:
        progress(max_passes * max(total, 1), max_passes * max(total, 1))
    if fits:
        return fits + (True,)
    if smallest:
        return smallest + (False,)
    return None, 0, total, False


def compress_pdf(path, level="medium", progress=None, gray=False, target_bytes=None):
    """Write a smaller copy next to the file. Returns a Result.

    With target_bytes the level is ignored: the best quality that fits that size is used.
    progress, if given, is called as progress(done, total).
    """
    old_size = os.path.getsize(path)
    if target_bytes is None:
        cfg = LEVELS[level]
        data, changed, total = _compress(path, cfg["dpi"], cfg["quality"], gray, progress)
        reached = None
    elif old_size <= target_bytes:
        return Result(None, old_size, old_size, 0, 0, True)  # already small enough: nothing to do
    else:
        data, changed, total, reached = _fit_to_size(path, target_bytes, gray, progress)

    if data is None or len(data) >= old_size * 0.98:
        return Result(None, old_size, old_size, 0, total, reached)
    out_path = unique_output(path)
    part_path = out_path + ".part"  # never leave a half-written PDF under the final name
    try:
        with open(part_path, "wb") as fh:
            fh.write(data)
        os.replace(part_path, out_path)
    finally:
        if os.path.exists(part_path):
            os.remove(part_path)
    return Result(out_path, old_size, len(data), changed, total, reached)


def run_json(files, level, gray=False, target_kb=None):
    """Machine-readable mode for the app: one JSON object per line on stdout."""

    def emit(**event):
        sys.stdout.write(json.dumps(event) + "\n")
        sys.stdout.flush()

    target = target_kb * 1024 if target_kb else None
    for index, path in enumerate(files):
        emit(event="start", index=index)
        last = [0.0]

        def progress(done, total, index=index, last=last):
            now = time.time()
            if done in (0, total) or now - last[0] >= 0.05:
                last[0] = now
                emit(event="progress", index=index, done=done, total=total)

        try:
            result = compress_pdf(path, level, progress, gray=gray, target_bytes=target)
        except Exception as exc:
            emit(event="error", index=index, message=str(exc) or exc.__class__.__name__)
            continue
        if result.out is None:
            if target and result.reached and result.total == 0:
                reason = "under_target"
            else:
                reason = "no_images" if result.total == 0 else "already_small"
            emit(event="unchanged", index=index, size=result.old, reason=reason)
        else:
            emit(event="done", index=index, out=result.out, old=result.old, new=result.new,
                 changed=result.changed, total=result.total, reached=result.reached)
    return 0


def run_text(files, level, gray=False, target_kb=None):
    target = target_kb * 1024 if target_kb else None
    failures = 0
    lines = []
    for path in files:
        name = os.path.basename(path)
        try:
            result = compress_pdf(path, level, gray=gray, target_bytes=target)
        except Exception as exc:  # report and continue with the next file
            failures += 1
            lines.append("✗ %s\n   تعذّر الضغط: %s" % (name, exc))
            continue
        if result.out is None:
            if target and result.reached:
                why = "أصغر من الحجم المطلوب أصلاً"
            else:
                why = "ما فيه صور" if result.total == 0 else "صوره مضغوطة أصلاً"
            lines.append("• %s\n   ما تغيّر (%s) — الحجم %s" % (name, why, human(result.old)))
        else:
            saved = 100.0 * (result.old - result.new) / result.old
            note = "\n   ما وصل للحجم المطلوب، وهذا أصغر ما يمكن" if result.reached is False else ""
            lines.append(
                "✓ %s\n   %s ← %s (أصغر بـ %d٪) — ضُغطت %d من %d من الصور%s\n   الملف الجديد: %s"
                % (name, human(result.old), human(result.new), round(saved), result.changed, result.total,
                   note, os.path.basename(result.out))
            )
    print("\n\n".join(lines))
    return 1 if failures == len(files) else 0


def _stop(signum, frame):
    raise SystemExit(143)  # unwinds through the finally blocks so no .part file is left


def add_arguments(parser):
    """Options shared by this script and engine.py's "compress" command."""
    parser.add_argument("--level", choices=list(LEVELS), default="medium")
    parser.add_argument("--gray", action="store_true", help="convert colour images to grayscale")
    parser.add_argument("--target-kb", type=int, default=None,
                        help="maximum size per file in KB; picks the best quality that fits (overrides --level)")
    parser.add_argument("files", nargs="+")


def main():
    parser = argparse.ArgumentParser(description="ضغط الصور داخل ملفات PDF")
    parser.add_argument("--json", action="store_true", help="print progress as JSON lines (used by the app)")
    add_arguments(parser)
    args = parser.parse_args()
    signal.signal(signal.SIGTERM, _stop)
    return (run_json if args.json else run_text)(args.files, args.level, args.gray, args.target_kb)


if __name__ == "__main__":
    sys.exit(main())
