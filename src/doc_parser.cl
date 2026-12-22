// Unified document parser for .cld, Markdown (.md), HTML (.html), and plain text (.txt).

import std.strings
import std.strbuf
import src.paths
import src.css

// Block kinds
// 1 = H1, 2 = H2, 3 = H3, 4 = H4
// 5 = Paragraph, 6 = Bullet, 7 = Numbered
// 8 = CodeBlock, 9 = Blockquote, 10 = Table, 11 = HorizontalRule
// 12 = PageBreak, 13 = Image

model DocMeta:
    title: string := ""
    subtitle: string := ""
    author: string := ""
    date: string := ""

model DocBlock:
    kind: int := 5
    text: string := ""
    prefix: string := ""
    lang: string := ""
    rows: vector[string]
    has_style: int := 0
    style: CssStyle
    th_style: CssStyle
    td_style: CssStyle
    flex_id: int := 0
    col_id: int := 0

model DocModel:
    meta: DocMeta
    blocks: vector[DocBlock]
    page_size: string := ""
    page_margin: int := -1
    page_landscape: int := 0

// Inline span kinds: 1 = normal (F1), 2 = bold (F2), 3 = italic (F3), 4 = code (F4)
model InlineSpan:
    font: int := 1
    text: string := ""
    link_url: string := ""

fn doc_split_lines(src: string) -> vector[string]:
    lines := vector[string]()
    n := len(src)
    mut start := 0
    mut i := 0
    while i < n:
        c := byte_at(src, i)
        if c == 10:
            mut end := i
            if end > start and byte_at(src, end - 1) == 13:
                end = end - 1
            list_push(lines, substring(src, start, end - start))
            start = i + 1
        i = i + 1
    if start <= n:
        mut end := n
        if end > start and byte_at(src, end - 1) == 13:
            end = end - 1
        if start < n or list_size(lines) == 0:
            list_push(lines, substring(src, start, end - start))
    return lines

fn doc_is_hr(trimmed: string) -> int:
    if len(trimmed) < 3:
        return 0
    c0 := byte_at(trimmed, 0)
    if c0 != 45 and c0 != 42 and c0 != 95:
        return 0
    mut count := 0
    mut i := 0
    while i < len(trimmed):
        c := byte_at(trimmed, i)
        if c == c0:
            count = count + 1
        elif c != 32:
            return 0
        i = i + 1
    if count >= 3:
        return 1
    return 0

fn doc_is_table_sep(trimmed: string) -> int:
    if str_contains(trimmed, "|") == 0 and str_contains(trimmed, "-") == 0:
        return 0
    mut has_dash := 0
    mut i := 0
    while i < len(trimmed):
        c := byte_at(trimmed, i)
        if c == 45:
            has_dash = 1
        elif c != 124 and c != 58 and c != 32 and c != 9:
            return 0
        i = i + 1
    return has_dash

fn doc_parse_numbered_prefix(trimmed: string) -> int:
    n := len(trimmed)
    mut i := 0
    while i < n and byte_at(trimmed, i) >= 48 and byte_at(trimmed, i) <= 57:
        i = i + 1
    if i == 0 or i + 1 >= n:
        return 0
    if (byte_at(trimmed, i) == 46 or byte_at(trimmed, i) == 41) and byte_at(trimmed, i + 1) == 32:
        return i + 2
    return 0

fn doc_split_table_row(line: string) -> string:
    mut t := str_trim(line)
    if len(t) > 0 and byte_at(t, 0) == 124:
        t = substring(t, 1, len(t) - 1)
    if len(t) > 0 and byte_at(t, len(t) - 1) == 124:
        t = substring(t, 0, len(t) - 1)
    return t

fn doc_parse_inline_spans(text: string) -> vector[InlineSpan]:
    spans := vector[InlineSpan]()
    n := len(text)
    sb := strbuf_new(64)
    mut i := 0

    while i < n:
        // Inline code: `...`
        if byte_at(text, i) == 96:
            mut j := i + 1
            while j < n and byte_at(text, j) != 96:
                j = j + 1
            if j < n:
                if sb.len > 0:
                    sp := InlineSpan(font=1, text=strbuf_finish(sb))
                    list_push(spans, sp)
                    strbuf_clear(sb)
                code_txt := substring(text, i + 1, j - i - 1)
                sp2 := InlineSpan(font=4, text=code_txt)
                list_push(spans, sp2)
                i = j + 1
                continue

        // Bold: **...** or __...__
        if i + 1 < n and ((byte_at(text, i) == 42 and byte_at(text, i + 1) == 42) or (byte_at(text, i) == 95 and byte_at(text, i + 1) == 95)):
            delim := byte_at(text, i)
            mut j := i + 2
            mut found := -1
            while j + 1 < n:
                if byte_at(text, j) == delim and byte_at(text, j + 1) == delim:
                    found = j
                    break
                j = j + 1
            if found >= 0:
                if sb.len > 0:
                    sp := InlineSpan(font=1, text=strbuf_finish(sb))
                    list_push(spans, sp)
                    strbuf_clear(sb)
                b_txt := substring(text, i + 2, found - (i + 2))
                sp2 := InlineSpan(font=2, text=b_txt)
                list_push(spans, sp2)
                i = found + 2
                continue

        // Strikethrough: ~~...~~
        if i + 1 < n and byte_at(text, i) == 126 and byte_at(text, i + 1) == 126:
            mut j := i + 2
            mut found := -1
            while j + 1 < n:
                if byte_at(text, j) == 126 and byte_at(text, j + 1) == 126:
                    found = j
                    break
                j = j + 1
            if found >= 0:
                if sb.len > 0:
                    sp := InlineSpan(font=1, text=strbuf_finish(sb))
                    list_push(spans, sp)
                    strbuf_clear(sb)
                st_txt := substring(text, i + 2, found - (i + 2))
                list_push(spans, InlineSpan(font=1, text=st_txt))
                i = found + 2
                continue

        // Italic: *...*
        if byte_at(text, i) == 42:
            mut j := i + 1
            while j < n and byte_at(text, j) != 42:
                j = j + 1
            if j < n and j > i + 1:
                if sb.len > 0:
                    sp := InlineSpan(font=1, text=strbuf_finish(sb))
                    list_push(spans, sp)
                    strbuf_clear(sb)
                it_txt := substring(text, i + 1, j - i - 1)
                sp2 := InlineSpan(font=3, text=it_txt)
                list_push(spans, sp2)
                i = j + 1
                continue

        // Markdown link: [label](url) -> clickable link span
        if byte_at(text, i) == 91:
            mut close_b := i + 1
            while close_b < n and byte_at(text, close_b) != 93:
                close_b = close_b + 1
            if close_b + 1 < n and byte_at(text, close_b + 1) == 40:
                mut close_p := close_b + 2
                while close_p < n and byte_at(text, close_p) != 41:
                    close_p = close_p + 1
                if close_p < n:
                    label := substring(text, i + 1, close_b - (i + 1))
                    url := substring(text, close_b + 2, close_p - (close_b + 2))
                    if url != "" and str_starts_with(url, "#") == 0:
                        if sb.len > 0:
                            sp := InlineSpan(font=1, text=strbuf_finish(sb))
                            list_push(spans, sp)
                            strbuf_clear(sb)
                        list_push(spans, InlineSpan(font=1, text=label, link_url=url))
                    else:
                        strbuf_push(sb, label)
                    i = close_p + 1
                    continue

        strbuf_push_char(sb, byte_at(text, i))
        i = i + 1

    if sb.len > 0:
        sp := InlineSpan(font=1, text=strbuf_finish(sb))
        list_push(spans, sp)
    strbuf_free(sb)
    return spans

fn doc_parse_frontmatter(lines: vector[string], &meta: DocMeta) -> int:
    n := list_size(lines)
    if n == 0:
        return 0
    first := str_trim(lines[(0)])
    if first != "---":
        return 0
    mut i := 1
    while i < n:
        t := str_trim(lines[(i)])
        if t == "---":
            return i + 1
        colon := -1
        mut k := 0
        while k < len(t):
            if byte_at(t, k) == 58:
                colon = k
                break
            k = k + 1
        if colon > 0:
            key := p_to_lower(str_trim(substring(t, 0, colon)))
            mut val := str_trim(substring(t, colon + 1, len(t) - colon - 1))
            if len(val) >= 2 and ((byte_at(val, 0) == 34 and byte_at(val, len(val) - 1) == 34) or (byte_at(val, 0) == 39 and byte_at(val, len(val) - 1) == 39)):
                val = substring(val, 1, len(val) - 2)
            if key == "title":
                meta.title = val
            elif key == "subtitle" or key == "description":
                meta.subtitle = val
            elif key == "author":
                meta.author = val
            elif key == "date":
                meta.date = val
        i = i + 1
    return 0

fn doc_parse_cld_or_md(src: string) -> DocModel:
    doc := DocModel()
    doc.meta = DocMeta()
    doc.blocks = vector[DocBlock]()

    lines := doc_split_lines(src)
    n := list_size(lines)
    mut i := doc_parse_frontmatter(lines, doc.meta)

    while i < n:
        raw := lines[(i)]
        t := str_trim(raw)

        if t == "":
            i = i + 1
            continue

        // Fenced code block: ```lang
        if str_starts_with(t, "```") == 1:
            lang := str_trim(substring(t, 3, len(t) - 3))
            sb := strbuf_new(256)
            i = i + 1
            while i < n:
                ct := str_trim(lines[(i)])
                if str_starts_with(ct, "```") == 1:
                    i = i + 1
                    break
                if sb.len > 0:
                    strbuf_push_char(sb, 10)
                strbuf_push(sb, lines[(i)])
                i = i + 1
            b := DocBlock(kind=8, text=strbuf_finish(sb), lang=lang, rows=vector[string]())
            strbuf_free(sb)
            list_push(doc.blocks, b)
            continue

        // Headings: # .. ####
        if str_starts_with(t, "#### ") == 1:
            list_push(doc.blocks, DocBlock(kind=4, text=str_trim(substring(t, 5, len(t) - 5)), rows=vector[string]()))
            i = i + 1
            continue
        if str_starts_with(t, "### ") == 1:
            list_push(doc.blocks, DocBlock(kind=3, text=str_trim(substring(t, 4, len(t) - 4)), rows=vector[string]()))
            i = i + 1
            continue
        if str_starts_with(t, "## ") == 1:
            list_push(doc.blocks, DocBlock(kind=2, text=str_trim(substring(t, 3, len(t) - 3)), rows=vector[string]()))
            i = i + 1
            continue
        if str_starts_with(t, "# ") == 1:
            htxt := str_trim(substring(t, 2, len(t) - 2))
            if doc.meta.title == "":
                doc.meta.title = htxt
            list_push(doc.blocks, DocBlock(kind=1, text=htxt, rows=vector[string]()))
            i = i + 1
            continue

        // Markdown/CLD image: ![alt](path)
        if str_starts_with(t, "![") == 1:
            mut rb := 2
            while rb < len(t) and byte_at(t, rb) != 93:
                rb = rb + 1
            if rb + 2 < len(t) and byte_at(t, rb + 1) == 40 and byte_at(t, len(t) - 1) == 41:
                alt_txt := substring(t, 2, rb - 2)
                img_src := str_trim(substring(t, rb + 2, len(t) - (rb + 2) - 1))
                if img_src != "":
                    list_push(doc.blocks, DocBlock(kind=13, text=img_src, prefix=alt_txt, rows=vector[string]()))
                    i = i + 1
                    continue

        // Explicit page break in .cld / .md
        if t == "===page===" or t == "<!-- pagebreak -->" or t == "\\pagebreak":
            list_push(doc.blocks, DocBlock(kind=12, rows=vector[string]()))
            i = i + 1
            continue

        // Table of contents placeholder
        if t == "[[TOC]]" or t == "[[toc]]" or t == "[TOC]":
            list_push(doc.blocks, DocBlock(kind=14, rows=vector[string]()))
            i = i + 1
            continue

        // Horizontal rule
        if doc_is_hr(t) == 1:
            list_push(doc.blocks, DocBlock(kind=11, rows=vector[string]()))
            i = i + 1
            continue

        // Blockquote (> ... or .cld ::note / ::callout)
        if str_starts_with(t, "> ") == 1 or t == ">":
            sb := strbuf_new(128)
            while i < n:
                qt := str_trim(lines[(i)])
                if str_starts_with(qt, "> ") == 1:
                    if sb.len > 0:
                        strbuf_push_char(sb, 32)
                    strbuf_push(sb, str_trim(substring(qt, 2, len(qt) - 2)))
                    i = i + 1
                elif qt == ">":
                    i = i + 1
                else:
                    break
            b := DocBlock(kind=9, text=strbuf_finish(sb), rows=vector[string]())
            strbuf_free(sb)
            list_push(doc.blocks, b)
            continue

        // .cld callout block: :::note / ::note
        if str_starts_with(t, "::") == 1:
            mut body := str_trim(substring(t, 2, len(t) - 2))
            if str_starts_with(body, ":") == 1:
                body = str_trim(substring(body, 1, len(body) - 1))
            if body != "":
                list_push(doc.blocks, DocBlock(kind=9, text=body, rows=vector[string]()))
            i = i + 1
            continue

        // Table: | col1 | col2 |
        if str_starts_with(t, "|") == 1 and str_contains(t, "|") == 1:
            trows := vector[string]()
            while i < n:
                rt := str_trim(lines[(i)])
                if str_starts_with(rt, "|") == 0:
                    break
                if doc_is_table_sep(rt) == 0:
                    list_push(trows, doc_split_table_row(rt))
                i = i + 1
            if list_size(trows) > 0:
                list_push(doc.blocks, DocBlock(kind=10, rows=trows))
            continue

        // Bullet list: - item or * item
        if str_starts_with(t, "- ") == 1 or str_starts_with(t, "* ") == 1:
            item_txt := str_trim(substring(t, 2, len(t) - 2))
            list_push(doc.blocks, DocBlock(kind=6, text=item_txt, prefix="-", rows=vector[string]()))
            i = i + 1
            continue

        // Numbered list: 1. item
        np := doc_parse_numbered_prefix(t)
        if np > 0:
            pref := str_trim(substring(t, 0, np))
            item_txt := str_trim(substring(t, np, len(t) - np))
            list_push(doc.blocks, DocBlock(kind=7, text=item_txt, prefix=pref, rows=vector[string]()))
            i = i + 1
            continue

        // Paragraph: join consecutive non-blank lines until next block element
        psb := strbuf_new(256)
        while i < n:
            pt := str_trim(lines[(i)])
            if pt == "":
                break
            if str_starts_with(pt, "#") == 1 or str_starts_with(pt, "```") == 1 or str_starts_with(pt, "> ") == 1 or str_starts_with(pt, "|") == 1 or str_starts_with(pt, "- ") == 1 or str_starts_with(pt, "* ") == 1 or doc_is_hr(pt) == 1 or doc_parse_numbered_prefix(pt) > 0:
                break
            if psb.len > 0:
                strbuf_push_char(psb, 32)
            strbuf_push(psb, pt)
            i = i + 1
        pb := DocBlock(kind=5, text=strbuf_finish(psb), rows=vector[string]())
        strbuf_free(psb)
        list_push(doc.blocks, pb)

    return doc

fn doc_decode_html_entities(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 8)
    mut i := 0
    while i < n:
        if byte_at(s, i) == 38:
            if str_starts_with(substring(s, i, n - i), "&amp;") == 1:
                strbuf_push_char(sb, 38)
                i = i + 5
                continue
            if str_starts_with(substring(s, i, n - i), "&lt;") == 1:
                strbuf_push_char(sb, 60)
                i = i + 4
                continue
            if str_starts_with(substring(s, i, n - i), "&gt;") == 1:
                strbuf_push_char(sb, 62)
                i = i + 4
                continue
            if str_starts_with(substring(s, i, n - i), "&quot;") == 1:
                strbuf_push_char(sb, 34)
                i = i + 6
                continue
            if str_starts_with(substring(s, i, n - i), "&#39;") == 1 or str_starts_with(substring(s, i, n - i), "&apos;") == 1:
                strbuf_push_char(sb, 39)
                if byte_at(s, i + 1) == 35:
                    i = i + 5
                else:
                    i = i + 6
                continue
            if str_starts_with(substring(s, i, n - i), "&nbsp;") == 1:
                strbuf_push_char(sb, 32)
                i = i + 6
                continue
        strbuf_push_char(sb, byte_at(s, i))
        i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn doc_strip_tags_keep_inline(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 16)
    mut i := 0
    while i < n:
        if byte_at(s, i) == 60:
            mut j := i + 1
            while j < n and byte_at(s, j) != 62:
                j = j + 1
            if j < n:
                tag := p_to_lower(str_trim(substring(s, i + 1, j - i - 1)))
                if tag == "strong" or tag == "b" or tag == "/strong" or tag == "/b":
                    strbuf_push(sb, "**")
                elif tag == "em" or tag == "i" or tag == "/em" or tag == "/i":
                    strbuf_push(sb, "*")
                elif tag == "code" or tag == "/code":
                    strbuf_push(sb, "`")
                elif tag == "br" or tag == "br/" or tag == "br /":
                    strbuf_push_char(sb, 32)
                i = j + 1
                continue
        strbuf_push_char(sb, byte_at(s, i))
        i = i + 1
    raw := strbuf_finish(sb)
    strbuf_free(sb)
    return str_trim(doc_decode_html_entities(raw))

fn doc_parse_html(src: string) -> DocModel:
    // Convert common HTML tags into clean Markdown/CLD and parse via doc_parse_cld_or_md.
    n := len(src)
    sb := strbuf_new(n + 64)
    mut i := 0
    mut in_pre := 0
    mut skip_depth := 0
    mut ol_count := 0

    while i < n:
        if byte_at(src, i) == 60:
            mut j := i + 1
            while j < n and byte_at(src, j) != 62:
                j = j + 1
            if j < n:
                raw_tag := str_trim(substring(src, i + 1, j - i - 1))
                tag := p_to_lower(raw_tag)
                if str_starts_with(tag, "script") == 1 or str_starts_with(tag, "style") == 1 or str_starts_with(tag, "head") == 1:
                    skip_depth = skip_depth + 1
                    i = j + 1
                    continue
                if tag == "/script" or tag == "/style" or tag == "/head":
                    if skip_depth > 0:
                        skip_depth = skip_depth - 1
                    i = j + 1
                    continue
                if skip_depth > 0:
                    i = j + 1
                    continue

                if str_starts_with(tag, "h1") == 1:
                    strbuf_push(sb, "\n# ")
                elif str_starts_with(tag, "h2") == 1:
                    strbuf_push(sb, "\n## ")
                elif str_starts_with(tag, "h3") == 1:
                    strbuf_push(sb, "\n### ")
                elif str_starts_with(tag, "h4") == 1:
                    strbuf_push(sb, "\n#### ")
                elif tag == "/h1" or tag == "/h2" or tag == "/h3" or tag == "/h4" or tag == "/p" or tag == "/div":
                    strbuf_push(sb, "\n\n")
                elif str_starts_with(tag, "p") == 1 and (len(tag) == 1 or byte_at(tag, 1) == 32):
                    strbuf_push(sb, "\n\n")
                elif str_starts_with(tag, "hr") == 1:
                    strbuf_push(sb, "\n---\n")
                elif str_starts_with(tag, "pre") == 1:
                    in_pre = 1
                    strbuf_push(sb, "\n```\n")
                elif tag == "/pre":
                    in_pre = 0
                    strbuf_push(sb, "\n```\n")
                elif str_starts_with(tag, "blockquote") == 1:
                    strbuf_push(sb, "\n> ")
                elif tag == "/blockquote":
                    strbuf_push(sb, "\n\n")
                elif str_starts_with(tag, "ol") == 1:
                    ol_count = 1
                elif tag == "/ol":
                    ol_count = 0
                elif str_starts_with(tag, "li") == 1:
                    if ol_count > 0:
                        strbuf_push(sb, "\n" + to_text(ol_count) + ". ")
                        ol_count = ol_count + 1
                    else:
                        strbuf_push(sb, "\n- ")
                elif tag == "/li":
                    strbuf_push(sb, "\n")
                elif str_starts_with(tag, "tr") == 1:
                    strbuf_push(sb, "\n|")
                elif str_starts_with(tag, "th") == 1 or str_starts_with(tag, "td") == 1:
                    strbuf_push(sb, " ")
                elif tag == "/th" or tag == "/td":
                    strbuf_push(sb, " |")
                elif tag == "strong" or tag == "b" or tag == "/strong" or tag == "/b":
                    strbuf_push(sb, "**")
                elif tag == "em" or tag == "i" or tag == "/em" or tag == "/i":
                    strbuf_push(sb, "*")
                elif (tag == "code" or tag == "/code") and in_pre == 0:
                    strbuf_push(sb, "`")
                elif str_starts_with(tag, "br") == 1:
                    strbuf_push_char(sb, 10)

                i = j + 1
                continue
        if skip_depth == 0:
            strbuf_push_char(sb, byte_at(src, i))
        i = i + 1

    md_equiv := doc_decode_html_entities(strbuf_finish(sb))
    strbuf_free(sb)
    return doc_parse_cld_or_md(md_equiv)

fn doc_parse_plain_text(src: string) -> DocModel:
    doc := DocModel()
    doc.meta = DocMeta()
    doc.blocks = vector[DocBlock]()
    lines := doc_split_lines(src)
    n := list_size(lines)
    mut i := 0
    while i < n:
        t := str_trim(lines[(i)])
        if t != "":
            list_push(doc.blocks, DocBlock(kind=5, text=t, rows=vector[string]()))
        i = i + 1
    return doc

fn doc_parse(src: string, format: string, path: string) -> DocModel:
    mut fmt := format
    if fmt == "auto":
        ext := p_lower_ext(path)
        if ext == ".html" or ext == ".htm":
            fmt = "html"
        elif ext == ".txt":
            fmt = "txt"
        else:
            fmt = "cld"
    if fmt == "html":
        return doc_parse_html(src)
    if fmt == "txt":
        return doc_parse_plain_text(src)
    return doc_parse_cld_or_md(src)
