// HTML + CSS parser for cluster-pdf.
// Supports single-file HTML+CSS with <style>, @page, inline style="...",
// explicit page separation (<div class="page">, page-break-before/after),
// styled headings, paragraphs, cards, lists, blockquotes, code blocks, and tables.

import std.strings
import std.strbuf
import src.paths
import src.css
import src.doc_parser

fn html_find_ci(hay: string, needle_low: string, start: int) -> int:
    hlen := len(hay)
    nlen := len(needle_low)
    if nlen == 0 or start + nlen > hlen:
        return -1
    mut i := start
    while i + nlen <= hlen:
        mut ok := 1
        mut k := 0
        while k < nlen:
            mut c := byte_at(hay, i + k)
            if c >= 65 and c <= 90:
                c = c + 32
            if c != byte_at(needle_low, k):
                ok = 0
                break
            k = k + 1
        if ok == 1:
            return i
        i = i + 1
    return -1

fn html_extract_attr(tag_body: string, attr_low: string) -> string:
    // Find attr="val" or attr='val' (case-insensitive attr name)
    n := len(tag_body)
    mut i := 0
    // Skip tag name
    while i < n and byte_at(tag_body, i) > 32:
        i = i + 1
    while i < n:
        while i < n and (byte_at(tag_body, i) == 32 or byte_at(tag_body, i) == 9 or byte_at(tag_body, i) == 10 or byte_at(tag_body, i) == 13):
            i = i + 1
        if i >= n:
            break
        ks := i
        while i < n and byte_at(tag_body, i) != 61 and byte_at(tag_body, i) > 32:
            i = i + 1
        key := p_to_lower(substring(tag_body, ks, i - ks))
        while i < n and byte_at(tag_body, i) <= 32:
            i = i + 1
        if i < n and byte_at(tag_body, i) == 61:
            i = i + 1
            while i < n and byte_at(tag_body, i) <= 32:
                i = i + 1
            mut val := ""
            if i < n and (byte_at(tag_body, i) == 34 or byte_at(tag_body, i) == 39):
                q := byte_at(tag_body, i)
                i = i + 1
                vs := i
                while i < n and byte_at(tag_body, i) != q:
                    i = i + 1
                val = substring(tag_body, vs, i - vs)
                if i < n:
                    i = i + 1
            else:
                vs := i
                while i < n and byte_at(tag_body, i) > 32:
                    i = i + 1
                val = substring(tag_body, vs, i - vs)
            if key == attr_low:
                return val
    return ""

fn html_has_class(cls_attr: string, target_low: string) -> int:
    parts := css_split_ws(p_to_lower(cls_attr))
    mut i := 0
    while i < list_size(parts):
        if parts[(i)] == target_low:
            return 1
        i = i + 1
    return 0

fn html_collect_styles_and_title(src: string, base_dir: string, &meta: DocMeta) -> CssSheet:
    css_sb := strbuf_new(512)
    mut lpos := 0
    while 1 == 1:
        l_idx := html_find_ci(src, "<link", lpos)
        if l_idx < 0:
            break
        lgt := html_find_ci(src, ">", l_idx)
        if lgt < 0:
            break
        lraw := substring(src, l_idx + 1, lgt - l_idx - 1)
        rel := p_to_lower(html_extract_attr(lraw, "rel"))
        href := html_extract_attr(lraw, "href")
        if (rel == "stylesheet" or p_lower_ext(href) == ".css") and href != "":
            mut css_path := href
            if byte_at(href, 0) != 47 and base_dir != "" and base_dir != ".":
                css_path = p_join(base_dir, href)
            mut ext_css := file_read(css_path)
            if ext_css == "" and css_path != href:
                ext_css = file_read(href)
            if ext_css != "":
                strbuf_push(css_sb, ext_css)
                strbuf_push_char(css_sb, 10)
        lpos = lgt + 1

    mut pos := 0
    while 1 == 1:
        s_idx := html_find_ci(src, "<style", pos)
        if s_idx < 0:
            break
        gt := html_find_ci(src, ">", s_idx)
        if gt < 0:
            break
        e_idx := html_find_ci(src, "</style>", gt + 1)
        if e_idx < 0:
            break
        strbuf_push(css_sb, substring(src, gt + 1, e_idx - gt - 1))
        strbuf_push_char(css_sb, 10)
        pos = e_idx + 8

    // Extract <title>...</title>
    t_idx := html_find_ci(src, "<title", 0)
    if t_idx >= 0:
        tgt := html_find_ci(src, ">", t_idx)
        te := html_find_ci(src, "</title>", tgt + 1)
        if tgt >= 0 and te > tgt:
            meta.title = str_trim(doc_decode_html_entities(substring(src, tgt + 1, te - tgt - 1)))

    css_all := strbuf_finish(css_sb)
    strbuf_free(css_sb)
    return css_parse_stylesheet(css_all)

fn html_tag_name(raw_tag: string) -> string:
    n := len(raw_tag)
    mut i := 0
    while i < n and byte_at(raw_tag, i) <= 32:
        i = i + 1
    s := i
    while i < n and byte_at(raw_tag, i) > 32 and (i == s or byte_at(raw_tag, i) != 47):
        i = i + 1
    return p_to_lower(substring(raw_tag, s, i - s))

fn html_flush_inline_text_flex(&txt_sb: StrBuf, &blocks: vector[DocBlock], kind: int, prefix: string, st: CssStyle, flex_id: int, col_id: int):
    raw := str_trim(doc_decode_html_entities(strbuf_finish(txt_sb)))
    strbuf_clear(txt_sb)
    if raw == "":
        return
    list_push(blocks, DocBlock(kind=kind, text=raw, prefix=prefix, rows=vector[string](), has_style=1, style=st, flex_id=flex_id, col_id=col_id))

fn html_parse_with_css_dir(src: string, base_dir: string) -> DocModel:
    doc := DocModel()
    doc.meta = DocMeta()
    blocks := vector[DocBlock]()

    sheet := html_collect_styles_and_title(src, base_dir, doc.meta)
    doc.page_size = sheet.page_size
    doc.page_margin = sheet.page_margin
    doc.page_landscape = sheet.page_landscape

    // Base body style
    root_st := css_resolve_style(sheet, css_new_style(), "body", "", "", "", 11)
    style_stack := vector[CssStyle]()
    tag_stack := vector[string]()
    list_push(style_stack, root_st)
    list_push(tag_stack, "body")

    n := len(src)
    mut i := 0
    mut skip_depth := 0
    mut in_pre := 0
    mut in_table := 0
    mut ol_count := 0
    mut page_count := 0
    mut active_kind := 5
    mut active_prefix := ""
    mut active_style := root_st
    mut cur_href := ""
    mut href_buf := strbuf_new(64)
    mut in_link := 0
    mut flex_depth := 0
    mut next_flex_id := 1
    mut cur_flex_id := 0
    mut cur_col_id := 0

    txt_sb := strbuf_new(256)
    pre_sb := strbuf_new(256)
    table_rows := vector[string]()
    mut cur_row := ""
    mut th_style := css_resolve_style(sheet, root_st, "th", "", "", "", 10)
    mut td_style := css_resolve_style(sheet, root_st, "td", "", "", "", 10)

    while i < n:
        if byte_at(src, i) == 60:
            mut j := i + 1
            while j < n and byte_at(src, j) != 62:
                j = j + 1
            if j < n:
                raw_tag := str_trim(substring(src, i + 1, j - i - 1))
                // Skip HTML comments <!-- ... -->
                if str_starts_with(raw_tag, "!--") == 1:
                    cend := html_find_ci(src, "-->", i + 4)
                    if cend >= 0:
                        i = cend + 3
                    else:
                        i = j + 1
                    continue

                tname := html_tag_name(raw_tag)
                if tname == "head" or tname == "style" or tname == "script":
                    skip_depth = skip_depth + 1
                    i = j + 1
                    continue
                if tname == "/head" or tname == "/style" or tname == "/script":
                    if skip_depth > 0:
                        skip_depth = skip_depth - 1
                    i = j + 1
                    continue
                if skip_depth > 0:
                    i = j + 1
                    continue

                // Closing tags
                if str_starts_with(tname, "/") == 1:
                    cname := substring(tname, 1, len(tname) - 1)
                    if cname == "pre":
                        in_pre = 0
                        code_txt := doc_decode_html_entities(strbuf_finish(pre_sb))
                        strbuf_clear(pre_sb)
                        list_push(blocks, DocBlock(kind=8, text=code_txt, rows=vector[string](), has_style=1, style=active_style, flex_id=cur_flex_id, col_id=cur_col_id))
                        active_kind = 5
                    elif cname == "h1" or cname == "h2" or cname == "h3" or cname == "h4" or cname == "p" or cname == "blockquote" or cname == "li":
                        html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                        active_kind = 5
                        active_prefix = ""
                    elif cname == "th" or cname == "td":
                        cell_txt := str_trim(doc_decode_html_entities(strbuf_finish(txt_sb)))
                        strbuf_clear(txt_sb)
                        if cur_row != "":
                            cur_row = cur_row + "|"
                        cur_row = cur_row + cell_txt
                    elif cname == "tr":
                        if cur_row != "":
                            list_push(table_rows, cur_row)
                            cur_row = ""
                    elif cname == "table":
                        in_table = 0
                        if list_size(table_rows) > 0:
                            tbl_st := style_stack[-1]
                            list_push(blocks, DocBlock(kind=10, rows=table_rows, has_style=1, style=tbl_st, th_style=th_style, td_style=td_style))
                            table_rows = vector[string]()
                    elif cname == "ol":
                        ol_count = 0
                    elif cname == "strong" or cname == "b":
                        if in_link == 1: strbuf_push(href_buf, "**") else: strbuf_push(txt_sb, "**")
                    elif cname == "em" or cname == "i":
                        if in_link == 1: strbuf_push(href_buf, "*") else: strbuf_push(txt_sb, "*")
                    elif cname == "code" and in_pre == 0:
                        if in_link == 1: strbuf_push(href_buf, "`") else: strbuf_push(txt_sb, "`")
                    elif cname == "a":
                        if in_link == 1:
                            ltxt := str_trim(strbuf_finish(href_buf))
                            strbuf_clear(href_buf)
                            if cur_href != "" and ltxt != "":
                                strbuf_push(txt_sb, "[" + ltxt + "](" + cur_href + ")")
                            else:
                                strbuf_push(txt_sb, ltxt)
                            in_link = 0
                            cur_href = ""
                    elif cname == "div" or cname == "section" or cname == "header" or cname == "footer" or cname == "article":
                        html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                        if list_size(style_stack) > 1:
                            popped := style_stack[-1]
                            if popped.page_break_after == 1:
                                list_push(blocks, DocBlock(kind=12, rows=vector[string]()))
                            if popped.display_flex == 1 and flex_depth > 0:
                                flex_depth = flex_depth - 1
                                if flex_depth == 0:
                                    cur_flex_id = 0
                                    cur_col_id = 0

                    if cname == "div" or cname == "section" or cname == "header" or cname == "footer" or cname == "article" or cname == "body" or cname == "table":
                        if list_size(style_stack) > 1:
                            list_pop(style_stack)
                            list_pop(tag_stack)
                            active_style = style_stack[-1]

                    i = j + 1
                    continue

                // Opening tags
                cls := html_extract_attr(raw_tag, "class")
                eid := html_extract_attr(raw_tag, "id")
                inl := html_extract_attr(raw_tag, "style")
                parent_st := style_stack[-1]
                elem_st := css_resolve_style(sheet, parent_st, tname, cls, eid, inl, 11)

                // Check explicit page separation: class="page" or page-break-before: always
                is_page_div := html_has_class(cls, "page")
                if is_page_div == 1:
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    if page_count > 0:
                        list_push(blocks, DocBlock(kind=12, rows=vector[string]()))
                    page_count = page_count + 1
                elif elem_st.page_break_before == 1 or html_has_class(cls, "page-break") == 1:
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    list_push(blocks, DocBlock(kind=12, rows=vector[string]()))

                if tname == "body":
                    style_stack[(0)] = elem_st
                    active_style = elem_st
                elif tname == "div" or tname == "section" or tname == "header" or tname == "footer" or tname == "article":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    if elem_st.display_flex == 1 and flex_depth == 0:
                        flex_depth = 1
                        cur_flex_id = next_flex_id
                        next_flex_id = next_flex_id + 1
                        cur_col_id = 0
                    elif flex_depth == 1 and list_size(style_stack) > 0 and style_stack[-1].display_flex == 1:
                        cur_col_id = cur_col_id + 1
                    list_push(style_stack, elem_st)
                    list_push(tag_stack, tname)
                    active_kind = 5
                    active_prefix = ""
                    active_style = elem_st
                elif tname == "h1":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    active_kind = 1; active_style = elem_st
                elif tname == "h2":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    active_kind = 2; active_style = elem_st
                elif tname == "h3":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    active_kind = 3; active_style = elem_st
                elif tname == "h4":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    active_kind = 4; active_style = elem_st
                elif tname == "p":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    active_kind = 5; active_style = elem_st
                elif tname == "blockquote":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    active_kind = 9; active_style = elem_st
                elif tname == "pre":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    in_pre = 1; active_style = elem_st
                elif tname == "hr":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    list_push(blocks, DocBlock(kind=11, rows=vector[string](), has_style=1, style=elem_st, flex_id=cur_flex_id, col_id=cur_col_id))
                elif tname == "ol":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    ol_count = 1
                elif tname == "ul":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    ol_count = 0
                elif tname == "li":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    if ol_count > 0:
                        active_kind = 7
                        active_prefix = to_text(ol_count) + "."
                        ol_count = ol_count + 1
                    else:
                        active_kind = 6
                        active_prefix = "-"
                    active_style = elem_st
                elif tname == "table":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    in_table = 1
                    table_rows = vector[string]()
                    list_push(style_stack, elem_st)
                    list_push(tag_stack, "table")
                    th_style = css_resolve_style(sheet, elem_st, "th", "", "", "", 10)
                    td_style = css_resolve_style(sheet, elem_st, "td", "", "", "", 10)
                elif tname == "tr":
                    cur_row = ""
                elif tname == "th":
                    strbuf_clear(txt_sb)
                    th_style = css_resolve_style(sheet, elem_st, "th", cls, eid, inl, 10)
                elif tname == "td":
                    strbuf_clear(txt_sb)
                    td_style = css_resolve_style(sheet, elem_st, "td", cls, eid, inl, 10)
                elif tname == "a":
                    cur_href = html_extract_attr(raw_tag, "href")
                    strbuf_clear(href_buf)
                    in_link = 1
                elif tname == "strong" or tname == "b":
                    if in_link == 1: strbuf_push(href_buf, "**") else: strbuf_push(txt_sb, "**")
                elif tname == "em" or tname == "i":
                    if in_link == 1: strbuf_push(href_buf, "*") else: strbuf_push(txt_sb, "*")
                elif tname == "code" and in_pre == 0:
                    if in_link == 1: strbuf_push(href_buf, "`") else: strbuf_push(txt_sb, "`")
                elif tname == "br":
                    if in_pre == 1:
                        strbuf_push_char(pre_sb, 10)
                    else:
                        strbuf_push_char(txt_sb, 32)
                elif tname == "img":
                    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
                    isrc := html_extract_attr(raw_tag, "src")
                    ialt := html_extract_attr(raw_tag, "alt")
                    iw_s := html_extract_attr(raw_tag, "width")
                    ih_s := html_extract_attr(raw_tag, "height")
                    if isrc != "":
                        list_push(blocks, DocBlock(kind=13, text=isrc, prefix=ialt, lang=iw_s + "x" + ih_s, rows=vector[string](), has_style=1, style=elem_st))

                i = j + 1
                continue

        ch := byte_at(src, i)
        if skip_depth == 0:
            if in_pre == 1:
                strbuf_push_char(pre_sb, ch)
            elif in_link == 1:
                if ch == 10 or ch == 13 or ch == 9:
                    strbuf_push_char(href_buf, 32)
                else:
                    strbuf_push_char(href_buf, ch)
            else:
                if ch == 10 or ch == 13 or ch == 9:
                    strbuf_push_char(txt_sb, 32)
                else:
                    strbuf_push_char(txt_sb, ch)
        i = i + 1

    html_flush_inline_text_flex(txt_sb, blocks, active_kind, active_prefix, active_style, cur_flex_id, cur_col_id)
    strbuf_free(txt_sb)
    strbuf_free(pre_sb)
    strbuf_free(href_buf)
    doc.blocks = blocks
    return doc

fn html_parse_with_css(src: string) -> DocModel:
    return html_parse_with_css_dir(src, ".")
