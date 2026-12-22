// CLI options and configuration for cluster-pdf.

import std.sysutil
import src.paths

model PdfOptions:
    input: string := ""
    output: string := ""
    format: string := "auto"
    page_size: string := "a4"
    margin: int := 54
    font_size: int := 11
    title: string := ""
    author: string := ""
    header: string := ""
    footer: string := ""
    font_path: string := ""
    font_bold_path: string := ""
    font_italic_path: string := ""
    font_mono_path: string := ""
    landscape: int := 0
    watermark: string := ""
    subject: string := ""
    keywords: string := ""
    toc: int := 0
    compress: int := 1
    page_numbers: int := 1
    force: int := 0
    json: int := 0
    quiet: int := 0

fn opt_is_supported_ext(path: string) -> int:
    ext := p_lower_ext(path)
    if ext == ".cld" or ext == ".md" or ext == ".markdown":
        return 1
    if ext == ".html" or ext == ".htm" or ext == ".txt" or ext == ".tex":
        return 1
    return 0

fn opt_page_width(sz: string) -> int:
    low := p_to_lower(sz)
    if low == "letter":
        return 612
    if low == "legal":
        return 612
    return 595

fn opt_page_height(sz: string) -> int:
    low := p_to_lower(sz)
    if low == "letter":
        return 792
    if low == "legal":
        return 1008
    return 842

fn opt_parse_int(s: string, fallback: int) -> int:
    if s == "":
        return fallback
    n := len(s)
    i := 0
    val := 0
    seen := 0
    while i < n:
        c := byte_at(s, i)
        if c >= 48 and c <= 57:
            val = val * 10 + (c - 48)
            seen = 1
        else:
            return fallback
        i = i + 1
    if seen == 0:
        return fallback
    return val

fn opt_parse_args(&o: PdfOptions) -> int:
    argc := sys_argc()
    i := 0
    while i < argc:
        a := sys_arg(i)
        if a == "-o" or a == "--output":
            if i + 1 >= argc:
                put "Error: missing value for " + a
                return 2
            i = i + 1
            o.output = sys_arg(i)
        elif a == "--format":
            if i + 1 >= argc:
                put "Error: missing value for --format"
                return 2
            i = i + 1
            o.format = p_to_lower(sys_arg(i))
        elif a == "--page":
            if i + 1 >= argc:
                put "Error: missing value for --page"
                return 2
            i = i + 1
            o.page_size = p_to_lower(sys_arg(i))
        elif a == "--margin":
            if i + 1 >= argc:
                put "Error: missing value for --margin"
                return 2
            i = i + 1
            o.margin = opt_parse_int(sys_arg(i), -1)
        elif a == "--font-size":
            if i + 1 >= argc:
                put "Error: missing value for --font-size"
                return 2
            i = i + 1
            o.font_size = opt_parse_int(sys_arg(i), -1)
        elif a == "--title":
            if i + 1 >= argc:
                put "Error: missing value for --title"
                return 2
            i = i + 1
            o.title = sys_arg(i)
        elif a == "--author":
            if i + 1 >= argc:
                put "Error: missing value for --author"
                return 2
            i = i + 1
            o.author = sys_arg(i)
        elif a == "--header":
            if i + 1 >= argc:
                put "Error: missing value for --header"
                return 2
            i = i + 1
            o.header = sys_arg(i)
        elif a == "--footer":
            if i + 1 >= argc:
                put "Error: missing value for --footer"
                return 2
            i = i + 1
            o.footer = sys_arg(i)
        elif a == "--font":
            if i + 1 >= argc:
                put "Error: missing value for --font"
                return 2
            i = i + 1
            o.font_path = sys_arg(i)
        elif a == "--font-bold":
            if i + 1 >= argc:
                put "Error: missing value for --font-bold"
                return 2
            i = i + 1
            o.font_bold_path = sys_arg(i)
        elif a == "--font-italic":
            if i + 1 >= argc:
                put "Error: missing value for --font-italic"
                return 2
            i = i + 1
            o.font_italic_path = sys_arg(i)
        elif a == "--font-mono":
            if i + 1 >= argc:
                put "Error: missing value for --font-mono"
                return 2
            i = i + 1
            o.font_mono_path = sys_arg(i)
        elif a == "--landscape":
            o.landscape = 1
        elif a == "--watermark":
            if i + 1 >= argc:
                put "Error: missing value for --watermark"
                return 2
            i = i + 1
            o.watermark = sys_arg(i)
        elif a == "--subject":
            if i + 1 >= argc:
                put "Error: missing value for --subject"
                return 2
            i = i + 1
            o.subject = sys_arg(i)
        elif a == "--keywords":
            if i + 1 >= argc:
                put "Error: missing value for --keywords"
                return 2
            i = i + 1
            o.keywords = sys_arg(i)
        elif a == "--toc":
            o.toc = 1
        elif a == "--no-compress":
            o.compress = 0
        elif a == "--no-page-numbers":
            o.page_numbers = 0
        elif a == "-f" or a == "--force":
            o.force = 1
        elif a == "-j" or a == "--json":
            o.json = 1
        elif a == "--quiet":
            o.quiet = 1
        elif str_starts_with(a, "-") == 1:
            put "Error: unknown option: " + a
            return 2
        else:
            if o.input == "":
                o.input = a
            elif o.output == "":
                o.output = a
            else:
                put "Error: unexpected argument: " + a
                return 2
        i = i + 1
    return 0

fn opt_validate(o: PdfOptions) -> string:
    if o.input == "":
        return "no input file or folder specified"
    if o.format != "auto" and o.format != "cld" and o.format != "md" and o.format != "html" and o.format != "txt" and o.format != "tex":
        return "invalid --format (expected auto, cld, md, html, txt, or tex)"
    if o.page_size != "a4" and o.page_size != "letter" and o.page_size != "legal":
        return "invalid --page (expected a4, letter, or legal)"
    if o.margin < 18 or o.margin > 144:
        return "invalid --margin (expected 18..144 pt)"
    if o.font_size < 7 or o.font_size > 24:
        return "invalid --font-size (expected 7..24 pt)"
    return ""
