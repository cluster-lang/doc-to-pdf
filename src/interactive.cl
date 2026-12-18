// Interactive wizard for cluster-pdf when launched without arguments.

import std.sysutil
import std.strings
import src.paths
import src.options

fn wiz_raw(s: string):
    n := string_length(s)
    if n == 0:
        return
    buf := mem_alloc(n + 1)
    mut i := 0
    while i < n:
        ptr_write_u8(ptr_add(buf, i), byte_at(s, i))
        i = i + 1
    sys_posix_write(1, buf, n)
    mem_free(buf)

fn wiz_read_line() -> string:
    mut out := ""
    one := mem_alloc(1)
    while 1 == 1:
        n := sys_posix_read(0, one, 1)
        if n <= 0:
            break
        b := ptr_read_u8(one)
        if b == 10:
            break
        if b != 13:
            out = out + chr(b)
    mem_free(one)
    return out

fn wiz_prompt(label: string) -> string:
    wiz_raw(label)
    return str_trim(wiz_read_line())

fn wiz_strip_quotes(s: string) -> string:
    n := len(s)
    if n >= 2:
        f := byte_at(s, 0)
        l := byte_at(s, n - 1)
        if (f == 34 and l == 34) or (f == 39 and l == 39):
            return substring(s, 1, n - 2)
    return s

fn wiz_collect_options(&o: PdfOptions) -> int:
    put "Cluster PDF v1.0.0 - pure Cluster (.cld / Markdown / HTML -> PDF)"
    put ""

    mut inp := ""
    while 1 == 1:
        inp = wiz_strip_quotes(wiz_prompt("Input file or folder (.cld, .md, .html, .txt): "))
        if inp == "":
            put "Please enter a file or folder path (or press Ctrl+C to exit)."
            continue
        if file_exists(inp) == 0 and fs_is_dir(inp) == 0:
            put "Path not found: " + inp
            continue
        break
    o.input = inp

    out_in := wiz_strip_quotes(wiz_prompt("Output .pdf path (blank = next to input): "))
    if out_in != "":
        o.output = out_in

    put ""
    put "Page size:  1) a4 (default)   2) letter   3) legal"
    pg := p_to_lower(wiz_prompt("Choose [1-3 or name] (default 1): "))
    if pg == "2" or pg == "letter":
        o.page_size = "letter"
    elif pg == "3" or pg == "legal":
        o.page_size = "legal"
    else:
        o.page_size = "a4"

    ow := p_to_lower(wiz_prompt("Overwrite existing .pdf files? [y/N]: "))
    if ow == "y" or ow == "yes":
        o.force = 1
    else:
        o.force = 0

    put ""
    return 0
