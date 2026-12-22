# doc-to-pdf (`cluster-pdf`)

> **Status:** This project is under active development — new features will be continuously added over time, and it is **ready for testing and real-world use**.

> **OS Support:** Ready to use on **Linux (Debian 12/13 / Ubuntu x86_64)** and **Windows (`.exe`)**. macOS (`arm64` / `x86_64`) binaries will be added soon via GitHub Actions.
>
> *Project status: Active development — more features are continuously being added.*

A fast, standalone, **100% pure Cluster** document-to-PDF converter. Turn **HTML + CSS**, **LaTeX (`.tex`) CVs/resumes**, **Markdown (`.md`)**, **`.cld`**, and **plain text (`.txt`)** into lightweight PDFs in **~1 ms** — with **zero Chromium, zero Python, and zero LaTeX/TeX installation** required.

---

## Quick Start (Clone & Run)

### Linux
```bash
git clone https://github.com/cluster-lang/doc-to-pdf.git
cd doc-to-pdf
./bin/cluster-pdf
```

### Windows
```bat
git clone https://github.com/cluster-lang/doc-to-pdf.git
cd doc-to-pdf
bin\cluster-pdf.exe
```

Running without arguments starts an **interactive wizard** that asks for:
1. Your input file or folder (`.html`, `.tex`, `.md`, `.cld`, `.txt`)
2. Output `.pdf` path (leave blank to save next to the input file)
3. Page size (`a4`, `letter`, or `legal`)
4. Whether to overwrite existing `.pdf` files

---

## Direct Command-Line Usage

Convert any file directly in one command:

```bash
# Convert a single-file HTML+CSS multi-page document
./bin/cluster-pdf examples/styled_multipage.html -f

# Convert a LaTeX CV / Resume (.tex) without installing texlive
./bin/cluster-pdf examples/resume.tex -f

# Convert a .cld or Markdown file with custom output path
./bin/cluster-pdf examples/sample.cld -o my_report.pdf -f

# Convert with a custom TrueType (.ttf) font
./bin/cluster-pdf examples/invoice.html --font /path/to/font.ttf -f

# Batch-convert every supported document in a folder
./bin/cluster-pdf my_docs/ -o pdf_output/ -f
```

---

## Supported Input Formats

### 1. Single-File HTML + CSS (`.html`, `.htm`)
Write a normal HTML file with embedded `<style>` and inline `style="..."`, and separate pages directly inside the HTML:
- **Explicit page breaks:**
  - Wrap each page in `<div class="page">...</div>` or `<section class="page">...</section>`
  - Or use `style="page-break-before: always;"` / `style="page-break-after: always;"`
- **Page size & margins in CSS:**
  - `@page { size: a4; margin: 48pt; }` (`a4`, `letter`, or `legal`)
- **Supported CSS properties:**
  - `color`, `background` / `background-color` (`#RRGGBB`, `#RGB`, `rgb(...)`, named colors)
  - `font-size` (`pt`, `px`, `em`, `mm`, `cm`, `in`), `font-weight`, `font-style`, `font-family` (`monospace`)
  - `text-align` (`left`, `center`, `right`)
  - `padding`, `margin`, `border`, `border-left`, `border-bottom`
- **Images:** `<img src="logo.png" width="120">` or `<img src="photo.jpg">` (JPEG & 8-bit PNG)

See [examples/styled_multipage.html](examples/styled_multipage.html) and its generated [examples/styled_multipage.pdf](examples/styled_multipage.pdf).

### 2. LaTeX CVs, Resumes & Documents (`.tex`)
Compile standard LaTeX resumes and reports without a 2–4 GB `texlive` installation:
- `\documentclass[a4paper|letterpaper]{...}`, `\usepackage[margin=...]{geometry}`
- `\title{}`, `\author{}`, `\date{}`, `\maketitle`
- `\section{}`, `\subsection{}`, `\subsubsection{}`
- `\textbf{}`, `\textit{}`, `\emph{}`, `\texttt{}`, `\href{url}{label}`, `\url{}`
- `\begin{itemize}` / `\begin{enumerate}` + `\item`
- `\resumeSubheading{}{}{}{}`, `\resumeProjectHeading{}{}`, `\resumeItem{}`
- `\begin{tabular}`, `\begin{verbatim}`, `\begin{center}`, `\begin{quote}`, `\includegraphics{}`, `\newpage`

See [examples/resume.tex](examples/resume.tex) and its generated [examples/resume.pdf](examples/resume.pdf).

### 3. `.cld` & Markdown (`.md`, `.markdown`, `.txt`)
- YAML frontmatter (`title`, `subtitle`, `author`, `date`)
- Headings (`#`–`####`), **bold**, *italic*, `` `code` ``, `[label](url)`, `![alt](image.png)`
- Fenced code blocks (` ``` `), pipe tables (`| a | b |`), blockquotes (`>` / `::note`), lists, `---`, and `===page===` for manual page breaks.

See [examples/sample.cld](examples/sample.cld) → [examples/sample.pdf](examples/sample.pdf).

---

## All CLI Options

| Flag | Description | Default |
| --- | --- | --- |
| `-o, --output <path>` | Output `.pdf` file or folder | Next to input |
| `--format <fmt>` | `auto \| cld \| md \| html \| tex \| txt` | `auto` |
| `--page <size>` | `a4 \| letter \| legal` | `a4` |
| `--landscape` | Use landscape page orientation | Off |
| `--margin <pt>` | Page margin in points (`18..144`) | `54` |
| `--font-size <pt>` | Base body font size (`7..24`) | `11` |
| `--font <path.ttf>` | Custom TrueType body font (`.ttf`) | Built-in Helvetica |
| `--font-bold <path.ttf>` | Custom TrueType bold font (`.ttf`) | Built-in Bold |
| `--title <text>` | Override PDF title & banner | From document |
| `--author <text>` | Override PDF author | From document |
| `--subject <text>` | Set PDF `/Subject` metadata | None |
| `--keywords <text>` | Set PDF `/Keywords` metadata | None |
| `--header <text>` | Running header (supports `{page}`, `{pages}`, `{title}`, `{author}`) | Document title |
| `--footer <text>` | Running footer (supports `{page}`, `{pages}`, `{title}`, `{author}`) | None |
| `--watermark <text>` | Diagonal translucent watermark across every page | None |
| `--toc` | Generate clickable Table of Contents page | Off |
| `--no-page-numbers` | Hide `Page X of Y` footer | Enabled |
| `-f, --force` | Overwrite existing `.pdf` files | Skip existing |
| `-j, --json` | Print JSON summary report | Off |
| `--quiet` | Suppress progress output | Off |
| `-h, --help` | Show help message | — |
| `-V, --version` | Show version | — |

---

## Performance & Size

Measured on Debian Linux (`x86_64`) converting [examples/styled_multipage.html](examples/styled_multipage.html) (3 pages):
- **`cluster-pdf`**: **1.20 ms** avg (`209 KB` Linux binary, `9,826 B` output PDF)
- `google-chrome --headless --print-to-pdf`: `433.41 ms` avg (`~350+ MB` install, `68,794 B` PDF)
- `libreoffice --headless --convert-to pdf`: `1,653.96 ms` avg (`~500+ MB` install, `76,909 B` PDF)

See [benchmark.md](benchmark.md) for full details.

---

## License

Free for personal, educational, academic, and research use. Commercial use requires a separate written license agreement. See [LICENSE](LICENSE).

For commercial licensing: **mohammadzaidkhanofficial@gmail.com**
