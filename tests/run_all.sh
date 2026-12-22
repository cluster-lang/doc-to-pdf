#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN_LLVM="$ROOT/bin/cluster-pdf"
BIN_CLIL="$ROOT/bin/cluster-pdf-clil"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "1) Test .cld -> PDF (A4) with LLVM binary"
"$BIN_LLVM" "$ROOT/examples/sample.cld" -o "$TMP/sample.pdf" -f --quiet
pdfinfo "$TMP/sample.pdf" | grep -q "PDF version:.*1.4"
pdftotext "$TMP/sample.pdf" - | grep -q "Cluster-PDF: Pure Native Document Engine"
pdftotext "$TMP/sample.pdf" - | grep -q "Page 1 of 1"

echo "2) Test .html -> PDF (Letter) with --footer"
"$BIN_LLVM" "$ROOT/examples/invoice.html" -o "$TMP/invoice.pdf" --page letter --footer "Invoice Footer" -f --quiet
pdfinfo "$TMP/invoice.pdf" | grep -q "612 x 792 pts (letter)"
pdftotext "$TMP/invoice.pdf" - | grep -q "Service Invoice #2026-041"
pdftotext "$TMP/invoice.pdf" - | grep -q "Invoice Footer"

echo "3) Test multi-page pagination"
python3 -c '
with open("'"$TMP"'/long.md", "w") as f:
    f.write("# Multi-Page Stress Test\n\n")
    for i in range(1, 80):
        f.write(f"## Section {i}\n\nParagraph {i} with **bold**, *italic*, and `code_{i}` content to test automatic page breaks.\n\n")
'
"$BIN_LLVM" "$TMP/long.md" -o "$TMP/long.pdf" -f --quiet
PAGES=$(pdfinfo "$TMP/long.pdf" | awk '/^Pages:/ {print $2}')
if [ "$PAGES" -lt 2 ]; then
    echo "FAIL: expected multi-page PDF, got $PAGES pages"
    exit 1
fi
pdftotext "$TMP/long.pdf" "$TMP/long.txt"
grep -q "Page 1 of $PAGES" "$TMP/long.txt"

echo "4) Test single-file HTML+CSS with explicit .page & page-break-before (3 pages)"
"$BIN_LLVM" "$ROOT/examples/styled_multipage.html" -o "$TMP/styled.pdf" -f --quiet
SPAGES=$(pdfinfo "$TMP/styled.pdf" | awk '/^Pages:/ {print $2}')
if [ "$SPAGES" != "3" ]; then
    echo "FAIL: expected 3 pages for styled_multipage.html, got $SPAGES"
    exit 1
fi
pdftotext "$TMP/styled.pdf" "$TMP/styled.txt"
grep -q "Page 3 of 3" "$TMP/styled.txt"

echo "5) Test PNG <img> embedding"
python3 - "$TMP" << 'PYEOF'
import sys, struct, zlib
tmp = sys.argv[1]
w, h = 16, 16
raw = bytearray()
for y in range(h):
    raw.append(0)
    for x in range(w):
        raw.extend((20, 80, 180))
def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(raw))) + chunk(b"IEND", b"")
open(tmp + "/tiny.png", "wb").write(png)
open(tmp + "/img.html", "w").write("<html><body><h1>Logo</h1><img src=\"tiny.png\" width=\"64\"></body></html>")
PYEOF
"$BIN_LLVM" "$TMP/img.html" -o "$TMP/img.pdf" -f --quiet
pdfimages -list "$TMP/img.pdf" | grep -q "16    16  rgb"

echo "6) Test LaTeX (.tex) CV/resume conversion"
"$BIN_LLVM" "$ROOT/examples/resume.tex" -o "$TMP/resume.pdf" -f --quiet
pdfinfo "$TMP/resume.pdf" | grep -q "Mohammad Zaid"
pdftotext "$TMP/resume.pdf" "$TMP/resume.txt"
grep -q "Lead Compiler" "$TMP/resume.txt"
grep -q "Cluster Language Project" "$TMP/resume.txt"

echo "7) Test JSON report + --static-rt zero libcluster_rt.so dependency"
OUT_JSON="$("$BIN_LLVM" "$ROOT/examples/sample.cld" -o "$TMP/sample_json.pdf" -f --json)"
echo "$OUT_JSON" | grep -q '"converted":1'
pdfinfo "$TMP/sample_json.pdf" | grep -q "PDF version:.*1.4"
if ldd "$BIN_LLVM" | grep -q "libcluster_rt"; then
    echo "FAIL: expected --static-rt binary without libcluster_rt.so"
    exit 1
fi

echo "8) Test RGBA /SMask + PLTE PNG, --landscape, --watermark, --toc, metadata, CSS & LaTeX"
python3 - "$TMP" << 'PYEOF'
import sys, struct, zlib
tmp = sys.argv[1]
w, h = 8, 8
def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
raw = b"".join(b"\x00" + b"".join(bytes([255, 0, 0, 0 if (x<4 and y<4) else 128]) for x in range(w)) for y in range(h))
open(tmp + "/rgba.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
raw3 = b"".join(b"\x00" + b"".join(bytes([0 if x<4 else 1]) for x in range(w)) for y in range(h))
open(tmp + "/plte.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 3, 0, 0, 0)) + chunk(b"PLTE", b"\x00\x78\xff\xff\xc8\x00") + chunk(b"tRNS", b"\x40\xff") + chunk(b"IDAT", zlib.compress(raw3)) + chunk(b"IEND", b""))
open(tmp + "/p3.html", "w").write("""<html><head><title>Phase 3</title></head><body>
<h1 style="text-transform: uppercase; text-decoration: underline;">Heading One</h1>
<p>Body with <img src="rgba.png" width="24"> and <img src="plte.png" width="24">.</p>
</body></html>""")
open(tmp + "/p3.tex", "w").write(r"""\documentclass{article}
\begin{document}
\section{Tex Test}
Hello \textcolor{blue}{ColoredText}!
\end{document}""")
PYEOF
"$BIN_LLVM" "$TMP/p3.html" -o "$TMP/p3.pdf" --landscape --watermark "CONFIDENTIAL" --toc --subject "Specs" --keywords "pdf,cluster" --header "{title} | {page}/{pages}" -f --quiet
pdfinfo "$TMP/p3.pdf" | grep -q "842 x 595 pts (A4)"
pdfinfo "$TMP/p3.pdf" | grep -q "Subject:.*Specs"
pdfimages -list "$TMP/p3.pdf" | grep -q "smask"
pdftotext "$TMP/p3.pdf" - | grep -q "HEADING ONE"
pdftotext "$TMP/p3.pdf" - | grep -q "Table of Contents"
pdftotext "$TMP/p3.pdf" - | grep -q "Phase 3 | 1/2"
"$BIN_LLVM" "$TMP/p3.tex" -o "$TMP/p3_tex.pdf" -f --quiet
pdftotext "$TMP/p3_tex.pdf" - | grep -q "ColoredText"

echo "ALL TESTS PASSED (pages in stress test: $PAGES)"
