// Entry point for cluster-pdf (pure Cluster .cld / Markdown / HTML -> PDF).

import std.sysutil
import src.options
import src.doc_parser
import src.html_css
import src.tex_parser
import src.layout
import src.interactive

fn print_usage():
    put "cluster-pdf 1.0.0 - pure Cluster .cld / Markdown / HTML to PDF generator"
    put ""
    put "USAGE:"
    put "  cluster-pdf <input> [output.pdf] [options]"
    put ""
    put "INPUTS:"
    put "  <input>                  .cld, .md, .markdown, .html, .htm, .tex, .txt file or folder"
    put "  -o, --output <path>      Output .pdf file or output directory"
    put "      --format <fmt>       auto | cld | md | html | tex | txt (default: auto)"
    put ""
    put "PAGE & TYPOGRAPHY:"
    put "      --page <size>        a4 | letter | legal (default: a4)"
    put "      --landscape          Use landscape page orientation"
    put "      --margin <pt>        Page margin in points 18..144 (default: 54)"
    put "      --font-size <pt>     Base body font size 7..24 (default: 11)"
    put "      --title <text>       Override document title"
    put "      --author <text>      Override document author"
    put "      --subject <text>     Set PDF /Subject metadata"
    put "      --keywords <text>    Set PDF /Keywords metadata"
    put "      --header <text>      Running header (supports [page]/[pages]/[title]/[author] in braces)"
    put "      --footer <text>      Running footer (supports [page]/[pages]/[title]/[author] in braces)"
    put "      --watermark <text>   Diagonal translucent watermark on every page"
    put "      --toc                Generate clickable Table of Contents page"
    put "      --font <path.ttf>    Custom TrueType body font (.ttf, full UTF-8)"
    put "      --font-bold <ttf>    Custom TrueType bold font (.ttf)"
    put "      --font-italic <ttf>  Custom TrueType italic font (.ttf)"
    put "      --font-mono <ttf>    Custom TrueType monospace font (.ttf)"
    put "      --no-compress        Disable FlateDecode stream compression"
    put "      --no-page-numbers    Disable 'Page X of Y' footer"
    put ""
    put "OUTPUT:"
    put "  -f, --force              Overwrite existing .pdf files (default: skip)"
    put "  -j, --json               Print machine-readable JSON report"
    put "      --quiet              Suppress progress output"
    put "  -h, --help               Show this help message"
    put "  -V, --version            Show version"

fn print_version():
    put "cluster-pdf 1.0.0 (pure Cluster, single binary)"

fn convert_one_file(in_path: string, out_path: string, o: PdfOptions, &ok_cnt: int, &skip_cnt: int, &fail_cnt: int):
    if o.force == 0 and file_exists(out_path) == 1:
        skip_cnt = skip_cnt + 1
        if o.quiet == 0 and o.json == 0:
            put "[SKIP] " + in_path + " -> " + out_path + " (exists, use --force)"
        return

    src := file_read(in_path)
    if src == "" and file_exists(in_path) == 0:
        fail_cnt = fail_cnt + 1
        put "Error: cannot read " + in_path
        return

    ext := p_lower_ext(in_path)
    mut dm := DocModel()
    if o.format == "html" or (o.format == "auto" and (ext == ".html" or ext == ".htm")):
        dm = html_parse_with_css_dir(src, p_dirname(in_path))
    elif o.format == "tex" or (o.format == "auto" and ext == ".tex"):
        dm = tex_parse_document(src)
    else:
        dm = doc_parse(src, o.format, in_path)
    pdf := lay_render_document(dm, o, p_dirname(in_path))
    pages := pdf_page_count(pdf)
    bytes_written := pdf_write(pdf, out_path)
    if bytes_written < 0:
        fail_cnt = fail_cnt + 1
        put "Error: failed to write " + out_path
        return

    ok_cnt = ok_cnt + 1
    if o.quiet == 0 and o.json == 0:
        put "[OK] " + in_path + " -> " + out_path + " (" + to_text(pages) + " pages, " + to_text(bytes_written) + " bytes)"

fn main() -> int:
    if sys_arg_has("-h") == 1 or sys_arg_has("--help") == 1:
        print_usage()
        return 0
    if sys_arg_has("-V") == 1 or sys_arg_has("--version") == 1:
        print_version()
        return 0

    o := PdfOptions()
    if sys_argc() == 0:
        wiz_collect_options(o)
    else:
        prc := opt_parse_args(o)
        if prc != 0:
            return prc
        if o.input == "" and o.json == 0:
            wiz_collect_options(o)
    err := opt_validate(o)
    if err != "":
        put "Error: " + err
        put "Run 'cluster-pdf --help' for usage."
        return 2

    t0 := sys_mono_ms()
    mut ok_cnt := 0
    mut skip_cnt := 0
    mut fail_cnt := 0

    if fs_is_dir(o.input) == 1:
        entries := fs_list_dir(o.input)
        out_dir := if o.output != "": o.output else: o.input
        mut i := 0
        while i < list_size(entries):
            name := entries[(i)]
            if name != "." and name != "..":
                full := p_join(o.input, name)
                if fs_is_dir(full) == 0 and opt_is_supported_ext(full) == 1:
                    out_p := p_join(out_dir, p_stem(full) + ".pdf")
                    convert_one_file(full, out_p, o, ok_cnt, skip_cnt, fail_cnt)
            i = i + 1
    else:
        if file_exists(o.input) == 0:
            put "Error: input file not found: " + o.input
            return 1
        mut out_p := o.output
        if out_p == "":
            out_p = p_replace_ext(o.input, ".pdf")
        elif p_lower_ext(out_p) != ".pdf":
            out_p = out_p + ".pdf"
        convert_one_file(o.input, out_p, o, ok_cnt, skip_cnt, fail_cnt)

    dt := sys_mono_ms() - t0
    if o.json == 1:
        put "{\"converted\":" + to_text(ok_cnt) + ",\"skipped\":" + to_text(skip_cnt) + ",\"failed\":" + to_text(fail_cnt) + ",\"elapsed_ms\":" + to_text(dt) + "}"
    elif o.quiet == 0:
        put "Done: " + to_text(ok_cnt) + " converted, " + to_text(skip_cnt) + " skipped, " + to_text(fail_cnt) + " failed (" + to_text(dt) + " ms)"

    if fail_cnt > 0:
        return 1
    return 0
