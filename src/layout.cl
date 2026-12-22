// Layout and pagination engine for cluster-pdf (with CSS styling & explicit page breaks).

import std.strings
import src.options
import src.doc_parser
import src.pdf_writer
import src.img_embed
import src.ttf_embed

model WordToken:
    font: int := 1
    text: string := ""
    has_space: int := 0
    width_x10: int := 0
    link_url: string := ""

model LayoutCtx:
    doc: PdfDoc
    page_w: int := 595
    page_h: int := 842
    margin: int := 54
    body_w: int := 487
    base_size: int := 11
    y: int := 788
    bottom_y: int := 66
    top_y: int := 788
    custom_font_id: int := 0
    custom_bold_id: int := 0
    custom_italic_id: int := 0
    custom_mono_id: int := 0
    base_dir: string := "."
    img_cache_paths: vector[string]
    img_cache_ids: vector[int]
    toc_page_idx: int := -1

fn lay_new_page(&ctx: LayoutCtx):
    pdf_add_page(ctx.doc)
    ctx.y = ctx.top_y

fn lay_ensure_space(&ctx: LayoutCtx, need_h: int):
    if ctx.y - need_h < ctx.bottom_y:
        lay_new_page(ctx)

fn lay_tokenize_spans(ctx: LayoutCtx, spans: vector[InlineSpan], font_size: int, override_font: int) -> vector[WordToken]:
    tokens := vector[WordToken]()
    n_sp := list_size(spans)
    mut si := 0
    while si < n_sp:
        sp := spans[(si)]
        mut fnt := sp.font
        if override_font > 0:
            fnt = override_font
        elif fnt == 1 and ctx.custom_font_id > 0:
            fnt = ctx.custom_font_id
        elif fnt == 2 and ctx.custom_bold_id > 0:
            fnt = ctx.custom_bold_id
        elif fnt == 3 and ctx.custom_italic_id > 0:
            fnt = ctx.custom_italic_id
        elif fnt == 4 and ctx.custom_mono_id > 0:
            fnt = ctx.custom_mono_id
        txt := sp.text
        tlen := len(txt)
        mut i := 0
        while i < tlen:
            while i < tlen and byte_at(txt, i) == 32:
                i = i + 1
            if i >= tlen:
                break
            start := i
            while i < tlen and byte_at(txt, i) != 32:
                i = i + 1
            word := substring(txt, start, i - start)
            mut trailing_sp := 0
            if i < tlen and byte_at(txt, i) == 32:
                trailing_sp = 1
            elif si + 1 < n_sp:
                next_t := spans[(si + 1)].text
                if len(next_t) > 0 and byte_at(next_t, 0) == 32:
                    trailing_sp = 1
            w_x10 := pdf_measure_doc_text_pt_x10(ctx.doc, fnt, font_size, word)
            list_push(tokens, WordToken(font=fnt, text=word, has_space=trailing_sp, width_x10=w_x10, link_url=sp.link_url))
        si = si + 1
    return tokens

fn lay_measure_inline_lines(tokens: vector[WordToken], max_w: int, font_size: int) -> int:
    ntok := list_size(tokens)
    if ntok == 0:
        return 0
    max_w_x10 := max_w * 10
    space_w_x10 := pdf_measure_text_pt_x10(1, font_size, " ")
    mut lines := 0
    mut line_start := 0
    while line_start < ntok:
        mut cur_w_x10 := 0
        mut line_end := line_start
        while line_end < ntok:
            tok := tokens[(line_end)]
            mut add_w := tok.width_x10
            if line_end > line_start:
                add_w = add_w + space_w_x10
            if line_end > line_start and cur_w_x10 + add_w > max_w_x10:
                break
            cur_w_x10 = cur_w_x10 + add_w
            line_end = line_end + 1
        lines = lines + 1
        line_start = line_end
    return lines

fn lay_render_inline_aligned(&ctx: LayoutCtx, text: string, x_start: int, max_w: int, font_size: int, line_h: int, override_font: int, r: int, g: int, b: int, align: int):
    spans := doc_parse_inline_spans(text)
    if list_size(spans) == 0:
        return
    tokens := lay_tokenize_spans(ctx, spans, font_size, override_font)
    ntok := list_size(tokens)
    if ntok == 0:
        return

    max_w_x10 := max_w * 10
    space_w_x10 := pdf_measure_text_pt_x10(1, font_size, " ")

    mut line_start := 0
    while line_start < ntok:
        lay_ensure_space(ctx, line_h)
        mut cur_w_x10 := 0
        mut line_end := line_start
        while line_end < ntok:
            tok := tokens[(line_end)]
            mut add_w := tok.width_x10
            if line_end > line_start:
                add_w = add_w + space_w_x10
            if line_end > line_start and cur_w_x10 + add_w > max_w_x10:
                break
            cur_w_x10 = cur_w_x10 + add_w
            line_end = line_end + 1

        mut offset_x_x10 := 0
        if align == 1:
            offset_x_x10 = (max_w_x10 - cur_w_x10) / 2
            if offset_x_x10 < 0:
                offset_x_x10 = 0
        elif align == 2:
            offset_x_x10 = max_w_x10 - cur_w_x10
            if offset_x_x10 < 0:
                offset_x_x10 = 0

        pdf_set_fill_rgb(ctx.doc, r, g, b)
        mut cur_x_x10 := x_start * 10 + offset_x_x10
        mut k := line_start
        baseline_y := ctx.y - font_size
        while k < line_end:
            tok := tokens[(k)]
            if k > line_start:
                cur_x_x10 = cur_x_x10 + space_w_x10
            draw_x := (cur_x_x10 + 5) / 10
            if tok.font == 4 and override_font == 0:
                pad_w := (tok.width_x10 + 40) / 10
                pdf_set_fill_rgb(ctx.doc, 240, 242, 245)
                pdf_fill_rect(ctx.doc, draw_x - 2, baseline_y - 2, pad_w, font_size + 3)
                pdf_set_fill_rgb(ctx.doc, 180, 40, 70)
                pdf_draw_text(ctx.doc, 4, font_size, draw_x, baseline_y, tok.text)
                pdf_set_fill_rgb(ctx.doc, r, g, b)
                cur_x_x10 = cur_x_x10 + tok.width_x10
                k = k + 1
            elif tok.link_url != "":
                link_w := (tok.width_x10 + 5) / 10
                pdf_set_fill_rgb(ctx.doc, 24, 90, 185)
                pdf_draw_text(ctx.doc, tok.font, font_size, draw_x, baseline_y, tok.text)
                pdf_set_stroke_rgb(ctx.doc, 24, 90, 185)
                pdf_draw_line(ctx.doc, draw_x, baseline_y - 1, draw_x + link_w, baseline_y - 1, 5)
                pdf_add_link(ctx.doc, draw_x, baseline_y - 2, link_w, font_size + 3, tok.link_url)
                pdf_set_fill_rgb(ctx.doc, r, g, b)
                cur_x_x10 = cur_x_x10 + tok.width_x10
                k = k + 1
            else:
                // Batch contiguous same-font words into one PDF Tj command
                run_font := tok.font
                run_sb := strbuf_new(64)
                strbuf_push(run_sb, tok.text)
                cur_x_x10 = cur_x_x10 + tok.width_x10
                k = k + 1
                while k < line_end:
                    next_tok := tokens[(k)]
                    if next_tok.font != run_font or (next_tok.font == 4 and override_font == 0) or next_tok.link_url != "":
                        break
                    strbuf_push_char(run_sb, 32)
                    strbuf_push(run_sb, next_tok.text)
                    cur_x_x10 = cur_x_x10 + space_w_x10 + next_tok.width_x10
                    k = k + 1
                run_txt := strbuf_finish(run_sb)
                strbuf_free(run_sb)
                pdf_draw_text(ctx.doc, run_font, font_size, draw_x, baseline_y, run_txt)

        ctx.y = ctx.y - line_h
        line_start = line_end

fn lay_render_inline(&ctx: LayoutCtx, text: string, x_start: int, max_w: int, font_size: int, line_h: int, override_font: int, r: int, g: int, b: int):
    lay_render_inline_aligned(ctx, text, x_start, max_w, font_size, line_h, override_font, r, g, b, 0)

fn lay_render_styled_box_block(&ctx: LayoutCtx, text: string, x_box: int, box_w: int, font_size: int, line_h: int, override_font: int, has_style: int, st: CssStyle, def_r: int, def_g: int, def_b: int):
    if has_style == 0:
        lay_render_inline_aligned(ctx, text, x_box, box_w, font_size, line_h, override_font, def_r, def_g, def_b, 0)
        return
    align := if st.text_align >= 0: st.text_align else: 0
    fg_r := if st.has_color == 1: st.fg_r else: def_r
    fg_g := if st.has_color == 1: st.fg_g else: def_g
    fg_b := if st.has_color == 1: st.fg_b else: def_b

    mut render_txt := text
    if st.text_transform == 1:
        render_txt = p_to_lower(render_txt)
        usb := strbuf_new(len(render_txt) + 4)
        mut ui := 0
        while ui < len(render_txt):
            uc := byte_at(render_txt, ui)
            if uc >= 97 and uc <= 122:
                strbuf_push_char(usb, uc - 32)
            else:
                strbuf_push_char(usb, uc)
            ui = ui + 1
        render_txt = strbuf_finish(usb)
        strbuf_free(usb)
    elif st.text_transform == 2:
        render_txt = p_to_lower(render_txt)

    has_box := if st.has_bg == 1 or st.border_w > 0 or st.border_left_w > 0 or st.border_bottom_w > 0 or st.pad_top > 0 or st.pad_bottom > 0 or st.pad_left > 0 or st.pad_right > 0: 1 else: 0
    if has_box == 0:
        lay_render_inline_aligned(ctx, render_txt, x_box, box_w, font_size, line_h, override_font, fg_r, fg_g, fg_b, align)
        if st.text_underline == 1:
            pdf_set_stroke_rgb(ctx.doc, fg_r, fg_g, fg_b)
            pdf_draw_line(ctx.doc, x_box, ctx.y + 2, x_box + box_w, ctx.y + 2, 6)
        return

    inner_w := box_w - st.pad_left - st.pad_right
    mut cw := inner_w
    if cw < 40:
        cw = 40
    spans := doc_parse_inline_spans(render_txt)
    tokens := lay_tokenize_spans(ctx, spans, font_size, override_font)
    n_lines := lay_measure_inline_lines(tokens, cw, font_size)
    if n_lines == 0:
        return
    box_h := n_lines * line_h + st.pad_top + st.pad_bottom
    lay_ensure_space(ctx, box_h + 2)

    box_bottom := ctx.y - box_h
    if st.has_bg == 1:
        pdf_set_fill_rgb(ctx.doc, st.bg_r, st.bg_g, st.bg_b)
        if st.border_radius > 0:
            pdf_fill_round_rect(ctx.doc, x_box, box_bottom, box_w, box_h, st.border_radius)
        else:
            pdf_fill_rect(ctx.doc, x_box, box_bottom, box_w, box_h)
    if st.border_w > 0:
        pdf_set_stroke_rgb(ctx.doc, st.bd_r, st.bd_g, st.bd_b)
        if st.border_radius > 0:
            pdf_stroke_round_rect(ctx.doc, x_box, box_bottom, box_w, box_h, st.border_radius, st.border_w)
        else:
            pdf_stroke_rect(ctx.doc, x_box, box_bottom, box_w, box_h, st.border_w)
    if st.border_left_w > 0:
        pdf_set_stroke_rgb(ctx.doc, st.bd_r, st.bd_g, st.bd_b)
        pdf_draw_line(ctx.doc, x_box, box_bottom, x_box, ctx.y, st.border_left_w)
    if st.border_bottom_w > 0:
        pdf_set_stroke_rgb(ctx.doc, st.bd_r, st.bd_g, st.bd_b)
        pdf_draw_line(ctx.doc, x_box, box_bottom, x_box + box_w, box_bottom, st.border_bottom_w)

    ctx.y = ctx.y - st.pad_top
    lay_render_inline_aligned(ctx, render_txt, x_box + st.pad_left, cw, font_size, line_h, override_font, fg_r, fg_g, fg_b, align)
    if st.text_underline == 1:
        pdf_set_stroke_rgb(ctx.doc, fg_r, fg_g, fg_b)
        pdf_draw_line(ctx.doc, x_box + st.pad_left, ctx.y + 2, x_box + st.pad_left + cw, ctx.y + 2, 6)
    ctx.y = box_bottom

fn lay_wrap_plain_lines(text: string, font_id: int, font_size: int, max_w: int) -> vector[string]:
    out := vector[string]()
    raw_lines := doc_split_lines(text)
    max_w_x10 := max_w * 10
    mut ri := 0
    while ri < list_size(raw_lines):
        line := raw_lines[(ri)]
        if line == "":
            list_push(out, "")
            ri = ri + 1
            continue
        mut pos := 0
        llen := len(line)
        while pos < llen:
            mut end := pos
            mut w_x10 := 0
            while end < llen:
                cw := (pdf_char_width_em(font_id, byte_at(line, end)) * font_size) / 100
                if end > pos and w_x10 + cw > max_w_x10:
                    break
                w_x10 = w_x10 + cw
                end = end + 1
            list_push(out, substring(line, pos, end - pos))
            pos = end
        ri = ri + 1
    return out

fn lay_render_code_block(&ctx: LayoutCtx, blk: DocBlock):
    mut csize := ctx.base_size - 2
    if blk.has_style == 1 and blk.style.font_size > 0:
        csize = blk.style.font_size
    if csize < 8:
        csize = 8
    line_h := csize + 4
    pad_x := if blk.has_style == 1 and blk.style.pad_left > 0: blk.style.pad_left else: 10
    pad_y := if blk.has_style == 1 and blk.style.pad_top > 0: blk.style.pad_top else: 8
    wrapped := lay_wrap_plain_lines(blk.text, 4, csize, ctx.body_w - pad_x * 2)
    n_lines := list_size(wrapped)
    if n_lines == 0:
        return

    bg_r := if blk.has_style == 1 and blk.style.has_bg == 1: blk.style.bg_r else: 245
    bg_g := if blk.has_style == 1 and blk.style.has_bg == 1: blk.style.bg_g else: 247
    bg_b := if blk.has_style == 1 and blk.style.has_bg == 1: blk.style.bg_b else: 250
    fg_r := if blk.has_style == 1 and blk.style.has_color == 1: blk.style.fg_r else: 38
    fg_g := if blk.has_style == 1 and blk.style.has_color == 1: blk.style.fg_g else: 45
    fg_b := if blk.has_style == 1 and blk.style.has_color == 1: blk.style.fg_b else: 56
    bd_r := if blk.has_style == 1 and blk.style.border_w > 0: blk.style.bd_r else: 215
    bd_g := if blk.has_style == 1 and blk.style.border_w > 0: blk.style.bd_g else: 220
    bd_b := if blk.has_style == 1 and blk.style.border_w > 0: blk.style.bd_b else: 228

    mut idx := 0
    while idx < n_lines:
        avail_h := ctx.y - ctx.bottom_y
        max_lines_here := (avail_h - pad_y * 2) / line_h
        if max_lines_here <= 0:
            lay_new_page(ctx)
            continue
        mut take := n_lines - idx
        if take > max_lines_here:
            take = max_lines_here
        box_h := take * line_h + pad_y * 2

        pdf_set_fill_rgb(ctx.doc, bg_r, bg_g, bg_b)
        pdf_fill_rect(ctx.doc, ctx.margin, ctx.y - box_h, ctx.body_w, box_h)
        pdf_set_stroke_rgb(ctx.doc, bd_r, bd_g, bd_b)
        pdf_stroke_rect(ctx.doc, ctx.margin, ctx.y - box_h, ctx.body_w, box_h, 6)

        mut ly := ctx.y - pad_y - csize
        pdf_set_fill_rgb(ctx.doc, fg_r, fg_g, fg_b)
        mut k := 0
        while k < take:
            pdf_draw_text(ctx.doc, 4, csize, ctx.margin + pad_x, ly, wrapped[(idx + k)])
            ly = ly - line_h
            k = k + 1

        ctx.y = ctx.y - box_h - 8
        idx = idx + take

fn lay_split_cells(row: string) -> vector[string]:
    cells := vector[string]()
    n := len(row)
    mut start := 0
    mut i := 0
    while i < n:
        if byte_at(row, i) == 124:
            list_push(cells, str_trim(substring(row, start, i - start)))
            start = i + 1
        i = i + 1
    list_push(cells, str_trim(substring(row, start, n - start)))
    return cells

fn lay_strip_inline_markers(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 8)
    mut i := 0
    while i < n:
        c := byte_at(s, i)
        if c == 42 and i + 1 < n and byte_at(s, i + 1) == 42:
            i = i + 2
            continue
        if c == 42 or c == 96:
            i = i + 1
            continue
        strbuf_push_char(sb, c)
        i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn lay_truncate_cell(s: string, font_id: int, size: int, max_w: int) -> string:
    clean := lay_strip_inline_markers(s)
    max_x10 := max_w * 10
    if pdf_measure_text_pt_x10(font_id, size, clean) <= max_x10:
        return clean
    mut end := len(clean)
    while end > 0:
        cand := substring(clean, 0, end) + "..."
        if pdf_measure_text_pt_x10(font_id, size, cand) <= max_x10:
            return cand
        end = end - 1
    return ""

fn lay_render_table(&ctx: LayoutCtx, blk: DocBlock):
    rows := blk.rows
    n_rows := list_size(rows)
    if n_rows == 0:
        return
    first_cells := lay_split_cells(rows[(0)])
    n_cols := list_size(first_cells)
    if n_cols == 0:
        return

    tsize := ctx.base_size - 1
    row_h := tsize + 12

    // Compute proportional column widths from max cell lengths
    col_lens := vector[int]()
    mut ci := 0
    while ci < n_cols:
        list_push(col_lens, 4)
        ci = ci + 1
    mut ri_w := 0
    while ri_w < n_rows:
        rcells := lay_split_cells(rows[(ri_w)])
        ci = 0
        while ci < n_cols and ci < list_size(rcells):
            cl := len(lay_strip_inline_markers(rcells[(ci)]))
            mut capped := cl
            if capped > 40:
                capped = 40
            if capped > col_lens[(ci)]:
                col_lens[(ci)] = capped
            ci = ci + 1
        ri_w = ri_w + 1
    mut total_len := 0
    ci = 0
    while ci < n_cols:
        total_len = total_len + col_lens[(ci)]
        ci = ci + 1
    col_widths := vector[int]()
    mut used_w := 0
    ci = 0
    while ci < n_cols:
        mut cw := (ctx.body_w * col_lens[(ci)]) / total_len
        if cw < 42:
            cw = 42
        if ci == n_cols - 1:
            cw = ctx.body_w - used_w
            if cw < 42:
                cw = 42
        list_push(col_widths, cw)
        used_w = used_w + cw
        ci = ci + 1
    tbl_total_w := used_w

    th_bg_r := if blk.has_style == 1 and blk.th_style.has_bg == 1: blk.th_style.bg_r else: 236
    th_bg_g := if blk.has_style == 1 and blk.th_style.has_bg == 1: blk.th_style.bg_g else: 240
    th_bg_b := if blk.has_style == 1 and blk.th_style.has_bg == 1: blk.th_style.bg_b else: 246
    th_fg_r := if blk.has_style == 1 and blk.th_style.has_color == 1: blk.th_style.fg_r else: 30
    th_fg_g := if blk.has_style == 1 and blk.th_style.has_color == 1: blk.th_style.fg_g else: 35
    th_fg_b := if blk.has_style == 1 and blk.th_style.has_color == 1: blk.th_style.fg_b else: 45

    td_fg_r := if blk.has_style == 1 and blk.td_style.has_color == 1: blk.td_style.fg_r else: 30
    td_fg_g := if blk.has_style == 1 and blk.td_style.has_color == 1: blk.td_style.fg_g else: 35
    td_fg_b := if blk.has_style == 1 and blk.td_style.has_color == 1: blk.td_style.fg_b else: 45
    has_td_bg := if blk.has_style == 1 and blk.td_style.has_bg == 1: 1 else: 0

    bd_r := if blk.has_style == 1 and blk.style.border_w > 0: blk.style.bd_r else: 200
    bd_g := if blk.has_style == 1 and blk.style.border_w > 0: blk.style.bd_g else: 206
    bd_b := if blk.has_style == 1 and blk.style.border_w > 0: blk.style.bd_b else: 216

    mut r_idx := 0
    while r_idx < n_rows:
        mut need_hdr := 0
        if ctx.y - (row_h + 4) < ctx.bottom_y:
            lay_new_page(ctx)
            if r_idx > 0:
                need_hdr = 1

        mut draw_pass := if need_hdr == 1: 0 else: 1
        while draw_pass <= 1:
            row_to_draw := if draw_pass == 0: 0 else: r_idx
            cells := lay_split_cells(rows[(row_to_draw)])
            ry := ctx.y - row_h

            if row_to_draw == 0:
                pdf_set_fill_rgb(ctx.doc, th_bg_r, th_bg_g, th_bg_b)
                pdf_fill_rect(ctx.doc, ctx.margin, ry, tbl_total_w, row_h)
            elif has_td_bg == 1:
                pdf_set_fill_rgb(ctx.doc, blk.td_style.bg_r, blk.td_style.bg_g, blk.td_style.bg_b)
                pdf_fill_rect(ctx.doc, ctx.margin, ry, tbl_total_w, row_h)

            pdf_set_stroke_rgb(ctx.doc, bd_r, bd_g, bd_b)
            pdf_stroke_rect(ctx.doc, ctx.margin, ry, tbl_total_w, row_h, 5)

            mut c := 0
            mut cx := ctx.margin
            while c < n_cols:
                cw := col_widths[(c)]
                if c > 0:
                    pdf_draw_line(ctx.doc, cx, ry, cx, ctx.y, 5)
                mut cell_txt := ""
                if c < list_size(cells):
                    cell_txt = cells[(c)]
                fnt := if row_to_draw == 0: 2 else: 1
                fit := lay_truncate_cell(cell_txt, fnt, tsize, cw - 10)
                if row_to_draw == 0:
                    pdf_set_fill_rgb(ctx.doc, th_fg_r, th_fg_g, th_fg_b)
                else:
                    pdf_set_fill_rgb(ctx.doc, td_fg_r, td_fg_g, td_fg_b)
                pdf_draw_text(ctx.doc, fnt, tsize, cx + 5, ry + 6, fit)
                cx = cx + cw
                c = c + 1

            ctx.y = ctx.y - row_h
            draw_pass = draw_pass + 1
        r_idx = r_idx + 1
    ctx.y = ctx.y - 8

fn lay_resolve_font(st: CssStyle, default_font: int) -> int:
    if st.font_mono == 1:
        return 4
    if st.font_bold == 1:
        return 2
    if st.font_italic == 1:
        return 3
    return default_font

fn lay_replace_str(s: string, old_s: string, new_s: string) -> string:
    slen := len(s)
    olen := len(old_s)
    if olen == 0 or slen < olen:
        return s
    sb := strbuf_new(slen + 16)
    mut i := 0
    while i < slen:
        if i + olen <= slen and substring(s, i, olen) == old_s:
            strbuf_push(sb, new_s)
            i = i + olen
        else:
            strbuf_push_char(sb, byte_at(s, i))
            i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn lay_expand_hf(tmpl: string, page_num: int, total_pages: int, title: string, author: string) -> string:
    if tmpl == "":
        return ""
    if str_contains(tmpl, chr(123)) == 0:
        return tmpl
    mut s := lay_replace_str(tmpl, chr(123) + "page" + chr(125), to_text(page_num))
    s = lay_replace_str(s, chr(123) + "pages" + chr(125), to_text(total_pages))
    s = lay_replace_str(s, chr(123) + "title" + chr(125), title)
    s = lay_replace_str(s, chr(123) + "author" + chr(125), author)
    return s

fn lay_render_toc_on_page(&ctx: LayoutCtx, toc_page: int):
    if toc_page < 0 or toc_page >= pdf_page_count(ctx.doc):
        return
    n_ol := list_size(ctx.doc.outlines)
    mut y := ctx.top_y - 20
    pdf_set_fill_rgb_on(ctx.doc, toc_page, 20, 28, 42)
    pdf_draw_text_on(ctx.doc, toc_page, 2, ctx.base_size + 7, ctx.margin, y, "Table of Contents")
    y = y - 10
    pdf_set_stroke_rgb_on(ctx.doc, toc_page, 60, 100, 170)
    pdf_draw_line_on(ctx.doc, toc_page, ctx.margin, y, ctx.page_w - ctx.margin, y, 10)
    y = y - 22

    if n_ol == 0:
        pdf_set_fill_rgb_on(ctx.doc, toc_page, 120, 128, 140)
        pdf_draw_text_on(ctx.doc, toc_page, 3, ctx.base_size, ctx.margin, y, "(No headings found)")
        return

    mut i := 0
    while i < n_ol and y >= ctx.bottom_y + 18:
        ol := ctx.doc.outlines[(i)]
        indent := (ol.level - 1) * 14
        mut fnt := 1
        mut sz := ctx.base_size - 1
        if ol.level == 1:
            fnt = 2
            sz = ctx.base_size
        pstr := to_text(ol.page_idx + 1)
        pw := (pdf_measure_text_pt_x10(fnt, sz, pstr) + 5) / 10
        pdf_set_fill_rgb_on(ctx.doc, toc_page, 32, 42, 62)
        pdf_draw_text_on(ctx.doc, toc_page, fnt, sz, ctx.margin + indent, y, ol.title)
        pdf_set_fill_rgb_on(ctx.doc, toc_page, 90, 100, 118)
        pdf_draw_text_on(ctx.doc, toc_page, 1, sz, ctx.page_w - ctx.margin - pw, y, pstr)
        pdf_add_link_on(ctx.doc, toc_page, ctx.margin + indent, y - 3, ctx.body_w - indent, sz + 6, "#page:" + to_text(ol.page_idx) + ":" + to_text(ol.y))
        y = y - (sz + 8)
        i = i + 1

fn lay_render_headers_footers(&ctx: LayoutCtx, o: PdfOptions, meta: DocMeta):
    total := pdf_page_count(ctx.doc)
    mut hdr_tmpl := o.header
    if hdr_tmpl == "" and meta.title != "":
        hdr_tmpl = meta.title
    ftr_tmpl := o.footer

    mut p := 0
    while p < total:
        if o.watermark != "":
            pdf_draw_watermark_on(ctx.doc, p, o.watermark, ctx.page_w, ctx.page_h)
        if hdr_tmpl != "" and (p > 0 or o.header != ""):
            hdr := lay_expand_hf(hdr_tmpl, p + 1, total, meta.title, meta.author)
            pdf_set_fill_rgb_on(ctx.doc, p, 120, 128, 140)
            pdf_draw_text_on(ctx.doc, p, 1, 9, ctx.margin, ctx.page_h - 32, hdr)
            pdf_set_stroke_rgb_on(ctx.doc, p, 222, 226, 232)
            pdf_draw_line_on(ctx.doc, p, ctx.margin, ctx.page_h - 38, ctx.page_w - ctx.margin, ctx.page_h - 38, 4)

        if ftr_tmpl != "" or o.page_numbers == 1:
            pdf_set_stroke_rgb_on(ctx.doc, p, 222, 226, 232)
            pdf_draw_line_on(ctx.doc, p, ctx.margin, 44, ctx.page_w - ctx.margin, 44, 4)
            pdf_set_fill_rgb_on(ctx.doc, p, 120, 128, 140)
            if ftr_tmpl != "":
                ftr := lay_expand_hf(ftr_tmpl, p + 1, total, meta.title, meta.author)
                pdf_draw_text_on(ctx.doc, p, 1, 9, ctx.margin, 28, ftr)
            if o.page_numbers == 1:
                pstr := "Page " + to_text(p + 1) + " of " + to_text(total)
                pw := (pdf_measure_text_pt_x10(1, 9, pstr) + 5) / 10
                pdf_draw_text_on(ctx.doc, p, 1, 9, ctx.page_w - ctx.margin - pw, 28, pstr)
        p = p + 1

fn lay_parse_img_dim(s: string) -> int:
    if s == "":
        return 0
    return css_parse_length_pt(s, 11)

fn lay_render_image_block(&ctx: LayoutCtx, blk: DocBlock, x_off: int, w_avail: int):
    mut cached_id := 0
    mut ci := 0
    while ci < list_size(ctx.img_cache_paths):
        if ctx.img_cache_paths[(ci)] == blk.text:
            cached_id = ctx.img_cache_ids[(ci)]
            break
        ci = ci + 1

    mut img := PdfImage()
    mut img_id := cached_id
    if img_id > 0:
        im_ref := ctx.doc.images[(img_id - 1)]
        img.width = im_ref.width
        img.height = im_ref.height
    else:
        img = img_load_for_pdf(blk.text, ctx.base_dir)
        if img.width <= 0 or img.height <= 0:
            if blk.prefix != "":
                lay_render_inline(ctx, "[Image: " + blk.prefix + "]", x_off, w_avail, ctx.base_size, ctx.base_size + 5, 3, 120, 128, 140)
                ctx.y = ctx.y - 6
            return
        img_id = pdf_add_image(ctx.doc, img)
        list_push(ctx.img_cache_paths, blk.text)
        list_push(ctx.img_cache_ids, img_id)

    // Parse optional WxH from blk.lang
    mut req_w := 0
    mut req_h := 0
    if blk.lang != "":
        mut xpos := -1
        mut k := 0
        while k < len(blk.lang):
            if byte_at(blk.lang, k) == 120:
                xpos = k
                break
            k = k + 1
        if xpos >= 0:
            req_w = lay_parse_img_dim(substring(blk.lang, 0, xpos))
            req_h = lay_parse_img_dim(substring(blk.lang, xpos + 1, len(blk.lang) - xpos - 1))

    // Default scale: 0.75 pt/px, clamped to w_avail
    mut draw_w := if req_w > 0: req_w else: (img.width * 3) / 4
    mut draw_h := if req_h > 0: req_h else: (img.height * 3) / 4
    if req_w > 0 and req_h == 0:
        draw_h = (draw_w * img.height) / img.width
    elif req_h > 0 and req_w == 0:
        draw_w = (draw_h * img.width) / img.height

    if draw_w > w_avail:
        draw_h = (draw_h * w_avail) / draw_w
        draw_w = w_avail
    max_page_h := ctx.top_y - ctx.bottom_y - 16
    if draw_h > max_page_h and max_page_h > 40:
        draw_w = (draw_w * max_page_h) / draw_h
        draw_h = max_page_h
    if draw_w < 1: draw_w = 1
    if draw_h < 1: draw_h = 1

    lay_ensure_space(ctx, draw_h + 8)
    mut ix := x_off
    if blk.has_style == 1:
        if blk.style.text_align == 1:
            ix = x_off + (w_avail - draw_w) / 2
        elif blk.style.text_align == 2:
            ix = x_off + w_avail - draw_w

    if img_id <= 0:
        return
    pdf_draw_image(ctx.doc, img_id, ix, ctx.y - draw_h, draw_w, draw_h)
    ctx.y = ctx.y - draw_h - 8

fn lay_render_single_block(&ctx: LayoutCtx, blk: DocBlock, base_x: int, base_w: int):
    if blk.kind == 12:
        lay_new_page(ctx)
        return

    st := blk.style
    if blk.has_style == 1 and st.mar_top > 0:
        ctx.y = ctx.y - st.mar_top

    mut x_off := base_x
    mut w_avail := base_w
    if blk.has_style == 1:
        x_off = x_off + st.mar_left
        w_avail = w_avail - st.mar_left - st.mar_right
        if w_avail < 60:
            w_avail = 60

    if blk.kind == 1:
        if blk.has_style == 0 or st.mar_top < 0:
            ctx.y = ctx.y - 6
        h_sz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size + 9
        h_lh := h_sz + 6
        lay_ensure_space(ctx, h_lh + 20)
        pdf_add_outline(ctx.doc, lay_strip_inline_markers(blk.text), 1, ctx.y)
        fnt := if blk.has_style == 1: lay_resolve_font(st, 2) else: 2
        lay_render_styled_box_block(ctx, blk.text, x_off, w_avail, h_sz, h_lh, fnt, blk.has_style, st, 20, 28, 42)
        if blk.has_style == 0 or (st.has_bg == 0 and st.border_bottom_w == 0):
            pdf_set_stroke_rgb(ctx.doc, 210, 216, 226)
            pdf_draw_line(ctx.doc, x_off, ctx.y + 2, x_off + w_avail, ctx.y + 2, 6)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 8)
    elif blk.kind == 2:
        if blk.has_style == 0 or st.mar_top < 0:
            ctx.y = ctx.y - 6
        h_sz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size + 5
        h_lh := h_sz + 5
        lay_ensure_space(ctx, h_lh + 16)
        pdf_add_outline(ctx.doc, lay_strip_inline_markers(blk.text), 2, ctx.y)
        fnt := if blk.has_style == 1: lay_resolve_font(st, 2) else: 2
        lay_render_styled_box_block(ctx, blk.text, x_off, w_avail, h_sz, h_lh, fnt, blk.has_style, st, 30, 42, 62)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 4)
    elif blk.kind == 3:
        if blk.has_style == 0 or st.mar_top < 0:
            ctx.y = ctx.y - 4
        h_sz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size + 2
        h_lh := h_sz + 5
        lay_ensure_space(ctx, h_lh + 14)
        pdf_add_outline(ctx.doc, lay_strip_inline_markers(blk.text), 3, ctx.y)
        fnt := if blk.has_style == 1: lay_resolve_font(st, 2) else: 2
        lay_render_styled_box_block(ctx, blk.text, x_off, w_avail, h_sz, h_lh, fnt, blk.has_style, st, 42, 54, 74)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 3)
    elif blk.kind == 4:
        if blk.has_style == 0 or st.mar_top < 0:
            ctx.y = ctx.y - 3
        h_sz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size + 1
        h_lh := h_sz + 4
        lay_ensure_space(ctx, h_lh + 10)
        fnt := if blk.has_style == 1: lay_resolve_font(st, 2) else: 2
        lay_render_styled_box_block(ctx, blk.text, x_off, w_avail, h_sz, h_lh, fnt, blk.has_style, st, 60, 72, 92)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 2)
    elif blk.kind == 5:
        psz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size
        mut lh := psz + 5
        if blk.has_style == 1 and st.line_height_x10 > 0:
            lh = st.line_height_x10 / 10
            if lh < psz + 2:
                lh = psz + 2
        fnt := if blk.has_style == 1: lay_resolve_font(st, 0) else: 0
        lay_render_styled_box_block(ctx, blk.text, x_off, w_avail, psz, lh, fnt, blk.has_style, st, 32, 36, 44)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 6)
    elif blk.kind == 6:
        psz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size
        lh := psz + 5
        lay_ensure_space(ctx, lh)
        pdf_set_fill_rgb(ctx.doc, 60, 100, 170)
        pdf_draw_text(ctx.doc, 2, psz, x_off + 8, ctx.y - psz, "*")
        fnt := if blk.has_style == 1: lay_resolve_font(st, 0) else: 0
        lay_render_styled_box_block(ctx, blk.text, x_off + 20, w_avail - 20, psz, lh, fnt, blk.has_style, st, 32, 36, 44)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 3)
    elif blk.kind == 7:
        psz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size
        lh := psz + 5
        lay_ensure_space(ctx, lh)
        pdf_set_fill_rgb(ctx.doc, 60, 100, 170)
        pdf_draw_text(ctx.doc, 2, psz, x_off + 4, ctx.y - psz, blk.prefix)
        fnt := if blk.has_style == 1: lay_resolve_font(st, 0) else: 0
        lay_render_styled_box_block(ctx, blk.text, x_off + 24, w_avail - 24, psz, lh, fnt, blk.has_style, st, 32, 36, 44)
        ctx.y = ctx.y - (if blk.has_style == 1 and st.mar_bottom >= 0: st.mar_bottom else: 3)
    elif blk.kind == 8:
        lay_render_code_block(ctx, blk)
    elif blk.kind == 9:
        psz := if blk.has_style == 1 and st.font_size > 0: st.font_size else: ctx.base_size
        lh := psz + 5
        start_y := ctx.y
        start_page := ctx.doc.cur_page
        fg_r := if blk.has_style == 1 and st.has_color == 1: st.fg_r else: 75
        fg_g := if blk.has_style == 1 and st.has_color == 1: st.fg_g else: 85
        fg_b := if blk.has_style == 1 and st.has_color == 1: st.fg_b else: 100
        lay_render_inline(ctx, blk.text, x_off + 14, w_avail - 18, psz, lh, 3, fg_r, fg_g, fg_b)
        if ctx.doc.cur_page == start_page:
            pdf_set_stroke_rgb(ctx.doc, 80, 120, 190)
            pdf_draw_line(ctx.doc, x_off + 4, start_y - 2, x_off + 4, ctx.y + 4, 24)
        ctx.y = ctx.y - 6
    elif blk.kind == 10:
        lay_render_table(ctx, blk)
    elif blk.kind == 11:
        lay_ensure_space(ctx, 14)
        ctx.y = ctx.y - 4
        pdf_set_stroke_rgb(ctx.doc, 200, 206, 216)
        pdf_draw_line(ctx.doc, x_off, ctx.y, x_off + w_avail, ctx.y, 8)
        ctx.y = ctx.y - 10
    elif blk.kind == 13:
        lay_render_image_block(ctx, blk, x_off, w_avail)
    elif blk.kind == 14:
        if ctx.toc_page_idx < 0:
            ctx.toc_page_idx = ctx.doc.cur_page
            lay_new_page(ctx)

    if blk.has_style == 1 and st.page_break_after == 1:
        lay_new_page(ctx)

fn lay_render_blocks(&ctx: LayoutCtx, blocks: vector[DocBlock]):
    n_blocks := list_size(blocks)
    mut bi := 0
    while bi < n_blocks:
        blk := blocks[(bi)]
        if blk.flex_id > 0:
            fid := blk.flex_id
            mut fend := bi + 1
            mut min_col := blk.col_id
            mut max_col := blk.col_id
            while fend < n_blocks and blocks[(fend)].flex_id == fid:
                cid := blocks[(fend)].col_id
                if cid < min_col: min_col = cid
                if cid > max_col: max_col = cid
                fend = fend + 1
            n_cols := (max_col - min_col) + 1
            if n_cols >= 2:
                gap := 14
                col_w := (ctx.body_w - gap * (n_cols - 1)) / n_cols
                row_start_y := ctx.y
                row_start_page := ctx.doc.cur_page
                mut min_y := row_start_y
                mut c := min_col
                while c <= max_col:
                    ctx.y = row_start_y
                    cx := ctx.margin + (c - min_col) * (col_w + gap)
                    mut k := bi
                    while k < fend:
                        if blocks[(k)].col_id == c:
                            lay_render_single_block(ctx, blocks[(k)], cx, col_w)
                        k = k + 1
                    if ctx.doc.cur_page == row_start_page and ctx.y < min_y:
                        min_y = ctx.y
                    c = c + 1
                if ctx.doc.cur_page == row_start_page:
                    ctx.y = min_y - 4
                bi = fend
                continue

        lay_render_single_block(ctx, blk, ctx.margin, ctx.body_w)
        bi = bi + 1

fn lay_render_document(dm: DocModel, o: PdfOptions, base_dir: string) -> PdfDoc:
    mut eff_page := o.page_size
    if dm.page_size != "" and sys_arg_has("--page") == 0:
        eff_page = dm.page_size
    mut eff_margin := o.margin
    if dm.page_margin > 0 and sys_arg_has("--margin") == 0:
        eff_margin = dm.page_margin

    mut pw := opt_page_width(eff_page)
    mut ph := opt_page_height(eff_page)
    if o.landscape == 1 or dm.page_landscape == 1:
        tmp_pw := pw
        pw = ph
        ph = tmp_pw

    mut doc_title := o.title
    if doc_title == "":
        doc_title = dm.meta.title
    mut doc_author := o.author
    if doc_author == "":
        doc_author = dm.meta.author

    ctx := LayoutCtx()
    ctx.doc = pdf_new(pw, ph, doc_title, doc_author)
    ctx.doc.subject = o.subject
    ctx.doc.keywords = o.keywords
    ctx.doc.compress = o.compress
    ctx.page_w = pw
    ctx.page_h = ph
    ctx.margin = eff_margin
    ctx.body_w = pw - eff_margin * 2
    ctx.base_size = o.font_size
    ctx.top_y = ph - eff_margin
    ctx.bottom_y = eff_margin + 12
    ctx.base_dir = base_dir
    ctx.img_cache_paths = vector[string]()
    ctx.img_cache_ids = vector[int]()

    if o.font_path != "":
        cf := ttf_load_font(o.font_path, p_stem(o.font_path))
        if len(cf.ttf_bytes) > 0:
            ctx.custom_font_id = pdf_add_ttf_font(ctx.doc, cf)
    if o.font_bold_path != "":
        cb := ttf_load_font(o.font_bold_path, p_stem(o.font_bold_path))
        if len(cb.ttf_bytes) > 0:
            ctx.custom_bold_id = pdf_add_ttf_font(ctx.doc, cb)
    if o.font_italic_path != "":
        ci_f := ttf_load_font(o.font_italic_path, p_stem(o.font_italic_path))
        if len(ci_f.ttf_bytes) > 0:
            ctx.custom_italic_id = pdf_add_ttf_font(ctx.doc, ci_f)
    if o.font_mono_path != "":
        cm_f := ttf_load_font(o.font_mono_path, p_stem(o.font_mono_path))
        if len(cm_f.ttf_bytes) > 0:
            ctx.custom_mono_id = pdf_add_ttf_font(ctx.doc, cm_f)

    lay_new_page(ctx)
    if o.toc == 1:
        ctx.toc_page_idx = ctx.doc.cur_page
        lay_new_page(ctx)

    // Render frontmatter banner if author/subtitle/date exist (or --title was passed)
    if dm.meta.subtitle != "" or doc_author != "" or dm.meta.date != "" or o.title != "":
        if doc_title != "":
            lay_render_inline(ctx, doc_title, ctx.margin, ctx.body_w, ctx.base_size + 11, ctx.base_size + 16, 2, 20, 28, 42)
        if dm.meta.subtitle != "":
            lay_render_inline(ctx, dm.meta.subtitle, ctx.margin, ctx.body_w, ctx.base_size + 1, ctx.base_size + 6, 3, 90, 98, 112)
        mut byline := ""
        if doc_author != "":
            byline = doc_author
        if dm.meta.date != "":
            if byline != "":
                byline = byline + "  |  " + dm.meta.date
            else:
                byline = dm.meta.date
        if byline != "":
            lay_render_inline(ctx, byline, ctx.margin, ctx.body_w, ctx.base_size - 1, ctx.base_size + 4, 1, 110, 118, 130)
        ctx.y = ctx.y - 4
        pdf_set_stroke_rgb(ctx.doc, 60, 100, 170)
        pdf_draw_line(ctx.doc, ctx.margin, ctx.y, ctx.page_w - ctx.margin, ctx.y, 12)
        ctx.y = ctx.y - 14

    lay_render_blocks(ctx, dm.blocks)
    if ctx.toc_page_idx >= 0:
        lay_render_toc_on_page(ctx, ctx.toc_page_idx)
    lay_render_headers_footers(ctx, o, dm.meta)
    return ctx.doc
