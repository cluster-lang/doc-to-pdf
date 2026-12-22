# cluster-pdf Benchmark & Production Readiness Report

Measured on Debian Linux (`x86_64`) converting [styled_multipage.html](examples/styled_multipage.html) (single-file HTML + CSS, 3 explicit pages) and [sample.cld](examples/sample.cld) (1 page).

---

## 1. Head-to-Head Measured Performance (`styled_multipage.html` → 3-Page PDF)

| Engine | Min Time | Avg Time | Output PDF Size | Binary / Install Footprint | Runtime Dependencies |
| --- | ---: | ---: | ---: | ---: | --- |
| **`cluster-pdf` (`--llvm -O2`)** | **1.07 ms** | **1.20 ms** | **9,826 B** | **209 KB** (`490 KB` `.exe`) | `libc`, `libm`, `libcluster_rt.so` (`.exe` static) |
| **`cluster-pdf` (`--clil`)** | **1.81 ms** | **3.01 ms** | **9,826 B** | **225 KB** | `libc`, `libm`, `libcluster_rt.so` |
| `google-chrome --headless --print-to-pdf` | 375.25 ms | 433.41 ms | 68,794 B | ~350+ MB (Chromium/Chrome) | Full browser + X11/Wayland/NSS/GTK libs |
| `libreoffice --headless --convert-to pdf` | 933.45 ms | 1,653.96 ms | 76,909 B | ~500+ MB (LibreOffice) | Full office suite + UNO/Java/GTK libs |

- **Speedup:** `cluster-pdf` is **~360× faster** than headless Chrome (`1.20 ms` vs `433.41 ms`) and **~1,378× faster** than LibreOffice (`1.20 ms` vs `1,653.96 ms`).
- **Output Size:** `cluster-pdf` generates **7× smaller PDFs** (`9.8 KB` vs `68.8 KB`) because it uses standard PDF Type1 fonts instead of embedding full font subsets for simple reports.

### Additional Format Measured (`sample.cld` → 1-Page PDF)
- `cluster-pdf` (`--llvm -O2`): **1.53 ms min / 2.20 ms avg**, output **10,843 B**.

---

## 2. Comparison vs Traditional Python & C++ PDF Stacks

| Stack | Typical Cold Start + Render | Deployment Footprint | External Dependencies |
| --- | --- | --- | --- |
| **Cluster (`cluster-pdf`)** | **~1.2 ms** | **209 KB** (Linux) / **490 KB** (Windows `.exe`) | Zero external PDF/browser libraries |
| **Python + WeasyPrint** | ~300–600 ms | ~90–150 MB (`python3` + wheels) | Python runtime + Cairo, Pango, HarfBuzz, GDK-PixBuf |
| **Python + ReportLab** | ~80–150 ms | ~40–60 MB (`python3` + wheels) | Python runtime + C extensions (`_rl_accel`, Pillow) |
| **Node.js + Puppeteer** | ~400–900 ms | ~350+ MB | Node.js + Chromium binary |
| **C++ + `wkhtmltopdf` / `libharu`** | ~5–150 ms | `libharu` (~1 MB) / `wkhtmltopdf` (~45 MB) | QtWebKit (deprecated, `wkhtmltopdf`) or manual C++ coordinates (`libharu`) |

### Why `cluster-pdf` Wins
1. **Near-zero cold start (~1 ms):** Ideal for serverless/CGI, CMS backends, invoice APIs, and batch pipelines converting thousands of `.cld`/`.md`/`.html` files per second.
2. **Tiny footprint:** A `209 KB` Linux binary / `490 KB` Windows `.exe` replaces 100–500 MB browser or Python/Cairo stacks.
3. **Pure-Cluster native pipeline:** No Chromium security surface, no Python `pip`/`venv` breakage, and deterministic output across Linux and Windows.

---

## 3. Production Readiness Verdict

**Verdict: Ready for production use on structured documents, invoices, reports, `.cld`/`.md` publishing, and controlled single-file HTML+CSS templates — NOT yet a drop-in replacement for arbitrary browser web pages.**

### Production-Ready Today
- `.cld`, Markdown (`.md`), plain text (`.txt`), and clean semantic HTML+CSS (`<style>`, `@page`, inline `style="..."`, `<div class="page">`, `page-break-before: always`).
- Automated invoice/receipt/report generation, `cluster-ssg` / `.cld` research-paper PDF export, and batch directory conversion with `--json` output.
- Verified with `pdfinfo` / `pdftotext` (PDF 1.4 compliant) and tested on Linux (`--llvm`, `--clil`) and Windows (`bin/cluster-pdf.exe` via `wine`).

### Resolved & Remaining Gaps
1. **Linux Runtime Packaging (Resolved):** `bin/cluster-pdf` is now built with `--static-rt`, so `ldd bin/cluster-pdf` links only `libc` and `libm` with **zero `libcluster_rt.so` dependency**.
2. **HTML/CSS & Image Support (Upgraded):** `<img>` supports JPEG, grayscale/RGB PNG, indexed `PLTE`+`tRNS` PNG, and RGBA/Gray+Alpha PNG with PDF `/SMask` transparency, plus `border-radius`, `display: flex` columns, `text-transform`, `text-decoration`, `--watermark`, `--landscape`, and clickable `--toc`. Arbitrary browser CSS Grid / JS-driven DOM remain out of scope.
3. **macOS Binary Verification:** `cluster-lang` now ships multi-OS binaries (`Linux x86_64`, `macOS arm64`, `Windows x86_64`); CI testing on `macos-latest` can build `cluster-pdf` natively.
