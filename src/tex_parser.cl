// Pure Cluster LaTeX (.tex) CV / Resume & Document parser for cluster-pdf.

import std.strings
import std.strbuf
import src.paths
import src.css
import src.doc_parser

fn tex_strip_comments(src: string) -> string:
    n := len(src)
    sb := strbuf_new(n + 16)
    mut i := 0
    while i < n:
        c := byte_at(src, i)
        if c == 92 and i + 1 < n and byte_at(src, i + 1) == 37:
            strbuf_push_char(sb, 92)
            strbuf_push_char(sb, 37)
            i = i + 2
            continue
        if c == 37:
            while i < n and byte_at(src, i) != 10:
                i = i + 1
            continue
        strbuf_push_char(sb, c)
        i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn tex_read_braced(s: string, start: int, &out_end: int) -> string:
    n := len(s)
    mut i := start
    while i < n and byte_at(s, i) <= 32:
        i = i + 1
    if i >= n or byte_at(s, i) != 123:
        out_end = start
        return ""
    i = i + 1
    content_start := i
    mut depth := 1
    while i < n and depth > 0:
        c := byte_at(s, i)
        if c == 92 and i + 1 < n:
            i = i + 2
            continue
        if c == 123:
            depth = depth + 1
        elif c == 125:
            depth = depth - 1
            if depth == 0:
                break
        i = i + 1
    out_end = if i < n: i + 1 else: n
    return substring(s, content_start, i - content_start)

fn tex_skip_opt_bracket(s: string, start: int, &out_opt: string) -> int:
    n := len(s)
    mut i := start
    while i < n and byte_at(s, i) <= 32:
        i = i + 1
    if i >= n or byte_at(s, i) != 91:
        out_opt = ""
        return start
    i = i + 1
    os := i
    mut depth := 1
    while i < n and depth > 0:
        c := byte_at(s, i)
        if c == 91: depth = depth + 1
        elif c == 93:
            depth = depth - 1
            if depth == 0: break
        i = i + 1
    out_opt = substring(s, os, i - os)
    if i < n:
        return i + 1
    return n

fn tex_convert_inline(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 32)
    mut i := 0
    while i < n:
        c := byte_at(s, i)
        if c == 92:
            if i + 1 >= n:
                break
            nc := byte_at(s, i + 1)
            // Escaped punctuation: \% \& \$ \# \_ \{ \} \\
            if nc == 37 or nc == 38 or nc == 36 or nc == 35 or nc == 95 or nc == 123 or nc == 125:
                strbuf_push_char(sb, nc)
                i = i + 2
                continue
            if nc == 92:
                strbuf_push_char(sb, 32)
                i = i + 2
                continue
            // Read command name
            mut k := i + 1
            while k < n:
                kc := byte_at(s, k)
                if (kc >= 65 and kc <= 90) or (kc >= 97 and kc <= 122):
                    k = k + 1
                else:
                    break
            cmd := substring(s, i + 1, k - (i + 1))
            if k < n and byte_at(s, k) == 42:
                k = k + 1

            mut nxt := k
            if cmd == "textbf":
                arg := tex_read_braced(s, k, nxt)
                strbuf_push(sb, "**" + tex_convert_inline(arg) + "**")
                i = nxt
                continue
            if cmd == "textit" or cmd == "emph":
                arg := tex_read_braced(s, k, nxt)
                strbuf_push(sb, "*" + tex_convert_inline(arg) + "*")
                i = nxt
                continue
            if cmd == "texttt":
                arg := tex_read_braced(s, k, nxt)
                strbuf_push(sb, "`" + tex_convert_inline(arg) + "`")
                i = nxt
                continue
            if cmd == "href":
                url := tex_read_braced(s, k, nxt)
                mut nxt2 := nxt
                label := tex_read_braced(s, nxt, nxt2)
                strbuf_push(sb, "[" + tex_convert_inline(label) + "](" + url + ")")
                i = nxt2
                continue
            if cmd == "url":
                u := tex_read_braced(s, k, nxt)
                strbuf_push(sb, u)
                i = nxt
                continue
            if cmd == "textcolor":
                _c_arg := tex_read_braced(s, k, nxt)
                mut nxt2 := nxt
                t_arg := tex_read_braced(s, nxt, nxt2)
                strbuf_push(sb, tex_convert_inline(t_arg))
                i = nxt2
                continue
            if cmd == "textsc" or cmd == "underline" or cmd == "textrm" or cmd == "textsf" or cmd == "text":
                arg := tex_read_braced(s, k, nxt)
                strbuf_push(sb, tex_convert_inline(arg))
                i = nxt
                continue
            if cmd == "hfill":
                strbuf_push(sb, "   ")
                i = k
                continue
            if cmd == "vspace" or cmd == "hspace":
                d_v := tex_read_braced(s, k, nxt)
                i = nxt
                continue
            if cmd == "large" or cmd == "Large" or cmd == "LARGE" or cmd == "huge" or cmd == "Huge" or cmd == "small" or cmd == "footnotesize" or cmd == "normalsize" or cmd == "bfseries" or cmd == "itshape" or cmd == "noindent" or cmd == "centering":
                i = k
                continue
            // Unknown command: if followed by {...}, emit inner text
            mut probe := k
            while probe < n and byte_at(s, probe) <= 32:
                probe = probe + 1
            if probe < n and byte_at(s, probe) == 123:
                arg := tex_read_braced(s, probe, nxt)
                strbuf_push(sb, tex_convert_inline(arg))
                i = nxt
                continue
            i = k
            continue

        if c == 123 or c == 125:
            // Skip stray braces
            i = i + 1
            continue
        if c == 126:
            strbuf_push_char(sb, 32)
            i = i + 1
            continue
        if c == 10 or c == 13 or c == 9:
            strbuf_push_char(sb, 32)
            i = i + 1
            continue
        strbuf_push_char(sb, c)
        i = i + 1

    out := str_trim(strbuf_finish(sb))
    strbuf_free(sb)
    return out

fn tex_flush_para(&psb: StrBuf, &blocks: vector[DocBlock], center: int):
    raw := str_trim(strbuf_finish(psb))
    strbuf_clear(psb)
    if raw == "":
        return
    txt := tex_convert_inline(raw)
    if txt == "":
        return
    mut st := CssStyle()
    mut hs := 0
    if center == 1:
        st.text_align = 1
        hs = 1
    list_push(blocks, DocBlock(kind=5, text=txt, rows=vector[string](), has_style=hs, style=st))

fn tex_parse_tabular(body: string) -> vector[string]:
    rows := vector[string]()
    // Split on "\\"
    n := len(body)
    mut start := 0
    mut i := 0
    while i <= n:
        is_end := if i == n: 1 else: 0
        is_row_br := if i + 1 < n and byte_at(body, i) == 92 and byte_at(body, i + 1) == 92: 1 else: 0
        if is_end == 1 or is_row_br == 1:
            mut r := str_trim(substring(body, start, i - start))
            if is_row_br == 1:
                i = i + 2
                start = i
            else:
                i = i + 1
            // Strip \hline, \toprule, \midrule, \bottomrule
            r = str_trim(r)
            if r == "" or str_starts_with(r, "\\hline") == 1 or str_starts_with(r, "\\toprule") == 1 or str_starts_with(r, "\\midrule") == 1 or str_starts_with(r, "\\bottomrule") == 1:
                if str_contains(r, "&") == 0:
                    continue
            // Replace '&' with '|'
            csb := strbuf_new(len(r) + 8)
            mut k := 0
            while k < len(r):
                if byte_at(r, k) == 38 and (k == 0 or byte_at(r, k - 1) != 92):
                    strbuf_push_char(csb, 124)
                else:
                    strbuf_push_char(csb, byte_at(r, k))
                k = k + 1
            row_clean := tex_convert_inline(strbuf_finish(csb))
            strbuf_free(csb)
            if row_clean != "":
                list_push(rows, row_clean)
            continue
        i = i + 1
    return rows

fn tex_find_sub(s: string, needle: string, start: int) -> int:
    hlen := len(s)
    nlen := len(needle)
    if nlen == 0 or start + nlen > hlen:
        return -1
    mut i := start
    while i + nlen <= hlen:
        if substring(s, i, nlen) == needle:
            return i
        i = i + 1
    return -1

fn tex_parse_document(raw_src: string) -> DocModel:
    doc := DocModel()
    doc.meta = DocMeta()
    blocks := vector[DocBlock]()

    src := tex_strip_comments(raw_src)
    n := len(src)

    // Extract preamble info before \begin{document}
    lb := chr(123)
    rb := chr(125)
    doc_start := tex_find_sub(src, "\\begin" + lb + "document" + rb, 0)
    mut body_start := 0
    if doc_start >= 0:
        preamble := substring(src, 0, doc_start)
        // Check letterpaper / a4paper
        if str_contains(preamble, "letterpaper") == 1:
            doc.page_size = "letter"
        elif str_contains(preamble, "legalpaper") == 1:
            doc.page_size = "legal"
        elif str_contains(preamble, "a4paper") == 1:
            doc.page_size = "a4"
        // Check geometry margin=...
        g_idx := tex_find_sub(preamble, "margin=", 0)
        if g_idx >= 0:
            gs := g_idx + 7
            mut ge := gs
            while ge < len(preamble) and byte_at(preamble, ge) != 44 and byte_at(preamble, ge) != 93 and byte_at(preamble, ge) > 32:
                ge = ge + 1
            mg := css_parse_length_pt(substring(preamble, gs, ge - gs), 11)
            if mg >= 18 and mg <= 144:
                doc.page_margin = mg
        body_start = doc_start + 16

    mut body_end := tex_find_sub(src, "\\end" + lb + "document" + rb, body_start)
    if body_end < 0:
        body_end = n

    // Scan preamble + body for \title, \author, \date
    t_pos := tex_find_sub(src, "\\title" + lb, 0)
    if t_pos >= 0 and t_pos < body_end:
        mut te := 0
        doc.meta.title = tex_convert_inline(tex_read_braced(src, t_pos + 6, te))
    a_pos := tex_find_sub(src, "\\author" + lb, 0)
    if a_pos >= 0 and a_pos < body_end:
        mut ae := 0
        doc.meta.author = tex_convert_inline(tex_read_braced(src, a_pos + 7, ae))
    d_pos := tex_find_sub(src, "\\date" + lb, 0)
    if d_pos >= 0 and d_pos < body_end:
        mut de := 0
        doc.meta.date = tex_convert_inline(tex_read_braced(src, d_pos + 5, de))

    psb := strbuf_new(256)
    mut list_mode := 0 // 0=none, 1=itemize, 2=enumerate
    mut ol_idx := 1
    mut in_center := 0
    mut in_quote := 0
    mut i := body_start

    while i < body_end:
        c := byte_at(src, i)

        // Blank line -> paragraph break
        if c == 10:
            mut j := i + 1
            mut nl_count := 1
            while j < body_end and (byte_at(src, j) == 32 or byte_at(src, j) == 9 or byte_at(src, j) == 10 or byte_at(src, j) == 13):
                if byte_at(src, j) == 10:
                    nl_count = nl_count + 1
                j = j + 1
            if nl_count >= 2:
                if in_quote == 1:
                    qtxt := tex_convert_inline(strbuf_finish(psb))
                    strbuf_clear(psb)
                    if qtxt != "":
                        list_push(blocks, DocBlock(kind=9, text=qtxt, rows=vector[string]()))
                else:
                    tex_flush_para(psb, blocks, in_center)
                i = j
                continue
            strbuf_push_char(psb, 32)
            i = i + 1
            continue

        if c == 92 and i + 1 < body_end:
            // Read command
            mut k := i + 1
            while k < body_end:
                kc := byte_at(src, k)
                if (kc >= 65 and kc <= 90) or (kc >= 97 and kc <= 122):
                    k = k + 1
                else:
                    break
            cmd := substring(src, i + 1, k - (i + 1))
            if k < body_end and byte_at(src, k) == 42:
                k = k + 1

            mut nxt := k
            if cmd == "section":
                tex_flush_para(psb, blocks, in_center)
                arg := tex_convert_inline(tex_read_braced(src, k, nxt))
                list_push(blocks, DocBlock(kind=1, text=arg, rows=vector[string]()))
                i = nxt
                continue
            if cmd == "subsection":
                tex_flush_para(psb, blocks, in_center)
                arg := tex_convert_inline(tex_read_braced(src, k, nxt))
                list_push(blocks, DocBlock(kind=2, text=arg, rows=vector[string]()))
                i = nxt
                continue
            if cmd == "subsubsection":
                tex_flush_para(psb, blocks, in_center)
                arg := tex_convert_inline(tex_read_braced(src, k, nxt))
                list_push(blocks, DocBlock(kind=3, text=arg, rows=vector[string]()))
                i = nxt
                continue
            if cmd == "newpage" or cmd == "clearpage" or cmd == "pagebreak":
                tex_flush_para(psb, blocks, in_center)
                list_push(blocks, DocBlock(kind=12, rows=vector[string]()))
                i = k
                continue
            if cmd == "tableofcontents":
                tex_flush_para(psb, blocks, in_center)
                list_push(blocks, DocBlock(kind=14, rows=vector[string]()))
                i = k
                continue
            if cmd == "hrule":
                tex_flush_para(psb, blocks, in_center)
                list_push(blocks, DocBlock(kind=11, rows=vector[string]()))
                i = k
                continue
            if cmd == "rule":
                tex_flush_para(psb, blocks, in_center)
                d_r1 := tex_read_braced(src, k, nxt)
                mut nxt2 := nxt
                d_r2 := tex_read_braced(src, nxt, nxt2)
                list_push(blocks, DocBlock(kind=11, rows=vector[string]()))
                i = nxt2
                continue
            if cmd == "maketitle":
                tex_flush_para(psb, blocks, in_center)
                i = k
                continue
            if cmd == "includegraphics":
                tex_flush_para(psb, blocks, in_center)
                mut opt_s := ""
                p1 := tex_skip_opt_bracket(src, k, opt_s)
                img_p := str_trim(tex_read_braced(src, p1, nxt))
                if img_p != "":
                    list_push(blocks, DocBlock(kind=13, text=img_p, rows=vector[string]()))
                i = nxt
                continue
            if cmd == "resumeSubheading":
                tex_flush_para(psb, blocks, in_center)
                t1 := tex_convert_inline(tex_read_braced(src, k, nxt))
                mut n2 := nxt
                t2 := tex_convert_inline(tex_read_braced(src, nxt, n2))
                mut n3 := n2
                t3 := tex_convert_inline(tex_read_braced(src, n2, n3))
                mut n4 := n3
                t4 := tex_convert_inline(tex_read_braced(src, n3, n4))
                list_push(blocks, DocBlock(kind=3, text=t1 + "  (" + t2 + ")", rows=vector[string]()))
                if t3 != "" or t4 != "":
                    list_push(blocks, DocBlock(kind=5, text="*" + t3 + "* -- " + t4, rows=vector[string]()))
                i = n4
                continue
            if cmd == "resumeProjectHeading":
                tex_flush_para(psb, blocks, in_center)
                t1 := tex_convert_inline(tex_read_braced(src, k, nxt))
                mut n2 := nxt
                t2 := tex_convert_inline(tex_read_braced(src, nxt, n2))
                list_push(blocks, DocBlock(kind=3, text=t1 + "  (" + t2 + ")", rows=vector[string]()))
                i = n2
                continue
            if cmd == "resumeItem":
                tex_flush_para(psb, blocks, in_center)
                arg := tex_convert_inline(tex_read_braced(src, k, nxt))
                if arg != "":
                    list_push(blocks, DocBlock(kind=6, text=arg, prefix="-", rows=vector[string]()))
                i = nxt
                continue
            if cmd == "item":
                tex_flush_para(psb, blocks, in_center)
                // Read until next \item or \end{
                mut end_it := i + 5
                while end_it < body_end:
                    if byte_at(src, end_it) == 92:
                        rem := substring(src, end_it, body_end - end_it)
                        if str_starts_with(rem, "\\item") == 1 or str_starts_with(rem, "\\end" + lb) == 1 or str_starts_with(rem, "\\begin" + lb) == 1:
                            break
                    end_it = end_it + 1
                it_txt := tex_convert_inline(substring(src, k, end_it - k))
                if it_txt != "":
                    if list_mode == 2:
                        list_push(blocks, DocBlock(kind=7, text=it_txt, prefix=to_text(ol_idx) + ".", rows=vector[string]()))
                        ol_idx = ol_idx + 1
                    else:
                        list_push(blocks, DocBlock(kind=6, text=it_txt, prefix="-", rows=vector[string]()))
                i = end_it
                continue
            if cmd == "begin":
                tex_flush_para(psb, blocks, in_center)
                env := str_trim(tex_read_braced(src, k, nxt))
                if env == "itemize" or env == "resumeItemListStart":
                    list_mode = 1
                    i = nxt
                    continue
                if env == "enumerate":
                    list_mode = 2
                    ol_idx = 1
                    i = nxt
                    continue
                if env == "center":
                    in_center = 1
                    i = nxt
                    continue
                if env == "quote":
                    in_quote = 1
                    i = nxt
                    continue
                if env == "verbatim" or env == "lstlisting":
                    end_tag := "\\end" + lb + env + rb
                    ep := tex_find_sub(src, end_tag, nxt)
                    ce := if ep >= 0: ep else: body_end
                    code_txt := str_trim(substring(src, nxt, ce - nxt))
                    list_push(blocks, DocBlock(kind=8, text=code_txt, rows=vector[string]()))
                    i = if ep >= 0: ep + len(end_tag) else: body_end
                    continue
                if env == "tabular":
                    mut col_spec := ""
                    nxt = tex_skip_opt_bracket(src, nxt, col_spec)
                    mut nxt2 := nxt
                    d_cols := tex_read_braced(src, nxt, nxt2)
                    end_tag := "\\end" + lb + "tabular" + rb
                    ep := tex_find_sub(src, end_tag, nxt2)
                    te := if ep >= 0: ep else: body_end
                    trows := tex_parse_tabular(substring(src, nxt2, te - nxt2))
                    if list_size(trows) > 0:
                        list_push(blocks, DocBlock(kind=10, rows=trows))
                    i = if ep >= 0: ep + len(end_tag) else: body_end
                    continue
                i = nxt
                continue
            if cmd == "end":
                if in_quote == 1:
                    qtxt := tex_convert_inline(strbuf_finish(psb))
                    strbuf_clear(psb)
                    if qtxt != "":
                        list_push(blocks, DocBlock(kind=9, text=qtxt, rows=vector[string]()))
                else:
                    tex_flush_para(psb, blocks, in_center)
                env := str_trim(tex_read_braced(src, k, nxt))
                if env == "itemize" or env == "enumerate":
                    list_mode = 0
                elif env == "center":
                    in_center = 0
                elif env == "quote":
                    in_quote = 0
                i = nxt
                continue

        strbuf_push_char(psb, c)
        i = i + 1

    tex_flush_para(psb, blocks, in_center)
    strbuf_free(psb)
    doc.blocks = blocks
    return doc
