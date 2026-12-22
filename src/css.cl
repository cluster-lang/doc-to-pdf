// Pure Cluster CSS parser for cluster-pdf (<style> rules, @page, inline style="...").

import std.strings
import std.strbuf
import src.paths

model CssStyle:
    has_color: int := 0
    fg_r: int := 32
    fg_g: int := 36
    fg_b: int := 44

    has_bg: int := 0
    bg_r: int := 255
    bg_g: int := 255
    bg_b: int := 255

    font_size: int := 0      // 0 = inherit/default, >0 in pt
    font_bold: int := -1     // -1 = inherit, 0 = normal, 1 = bold
    font_italic: int := -1   // -1 = inherit, 0 = normal, 1 = italic
    font_mono: int := -1     // -1 = inherit, 0 = sans, 1 = mono
    text_align: int := -1    // -1 = inherit, 0 = left, 1 = center, 2 = right
    text_transform: int := 0 // 0 = none, 1 = uppercase, 2 = lowercase
    text_underline: int := 0 // 1 = underline

    pad_top: int := 0
    pad_right: int := 0
    pad_bottom: int := 0
    pad_left: int := 0

    mar_top: int := -1       // -1 = default block spacing
    mar_bottom: int := -1
    mar_left: int := 0
    mar_right: int := 0

    border_w: int := 0       // in 1/10 pt (e.g. 10 = 1pt)
    border_left_w: int := 0
    border_bottom_w: int := 0
    border_radius: int := 0
    bd_r: int := 200
    bd_g: int := 206
    bd_b: int := 216

    line_height_x10: int := 0
    display_flex: int := 0
    width_pct: int := 0

    page_break_before: int := 0
    page_break_after: int := 0

model CssRule:
    selector: string := ""
    decls: string := ""

model CssSheet:
    rules: vector[CssRule]
    page_size: string := ""
    page_margin: int := -1
    page_landscape: int := 0

fn css_new_style() -> CssStyle = CssStyle()

fn css_hex_val(c: int) -> int:
    if c >= 48 and c <= 57:
        return c - 48
    if c >= 97 and c <= 102:
        return c - 87
    if c >= 65 and c <= 70:
        return c - 55
    return -1

fn css_parse_int_prefix(s: string) -> int:
    t := str_trim(s)
    n := len(t)
    if n == 0:
        return 0
    mut i := 0
    mut sign := 1
    if byte_at(t, 0) == 45:
        sign = -1
        i = 1
    mut val := 0
    while i < n:
        c := byte_at(t, i)
        if c >= 48 and c <= 57:
            val = val * 10 + (c - 48)
        else:
            break
        i = i + 1
    return val * sign

fn css_parse_length_pt(raw: string, base_pt: int) -> int:
    t := p_to_lower(str_trim(raw))
    if t == "" or t == "auto" or t == "none":
        return 0
    // Find numeric prefix (supporting decimal like 1.5em)
    n := len(t)
    mut i := 0
    mut whole := 0
    mut frac := 0
    mut frac_div := 1
    mut in_frac := 0
    mut sign := 1
    if n > 0 and byte_at(t, 0) == 45:
        sign = -1
        i = 1
    while i < n:
        c := byte_at(t, i)
        if c >= 48 and c <= 57:
            if in_frac == 1:
                if frac_div < 1000:
                    frac = frac * 10 + (c - 48)
                    frac_div = frac_div * 10
            else:
                whole = whole * 10 + (c - 48)
        elif c == 46 and in_frac == 0:
            in_frac = 1
        else:
            break
        i = i + 1
    unit := str_trim(substring(t, i, n - i))
    // Value in thousandths
    val_x1000 := sign * (whole * 1000 + (frac * 1000) / frac_div)
    if unit == "pt":
        return (val_x1000 + 500) / 1000
    if unit == "px" or unit == "":
        // 1px = 0.75pt
        return (val_x1000 * 3 + 2000) / 4000
    if unit == "in":
        return (val_x1000 * 72 + 500) / 1000
    if unit == "mm":
        // 1mm = 2.8346pt
        return (val_x1000 * 2835 + 500000) / 1000000
    if unit == "cm":
        return (val_x1000 * 28346 + 500000) / 1000000
    if unit == "em" or unit == "rem":
        return (val_x1000 * base_pt + 500) / 1000
    return (val_x1000 + 500) / 1000

fn css_parse_color(raw: string, &r: int, &g: int, &b: int) -> int:
    t := p_to_lower(str_trim(raw))
    if t == "" or t == "transparent" or t == "none" or t == "inherit":
        return 0
    if byte_at(t, 0) == 35:
        if len(t) == 7:
            r1 := css_hex_val(byte_at(t, 1))
            r2 := css_hex_val(byte_at(t, 2))
            g1 := css_hex_val(byte_at(t, 3))
            g2 := css_hex_val(byte_at(t, 4))
            b1 := css_hex_val(byte_at(t, 5))
            b2 := css_hex_val(byte_at(t, 6))
            if r1 >= 0 and r2 >= 0 and g1 >= 0 and g2 >= 0 and b1 >= 0 and b2 >= 0:
                r = r1 * 16 + r2
                g = g1 * 16 + g2
                b = b1 * 16 + b2
                return 1
        elif len(t) == 4:
            r1 := css_hex_val(byte_at(t, 1))
            g1 := css_hex_val(byte_at(t, 2))
            b1 := css_hex_val(byte_at(t, 3))
            if r1 >= 0 and g1 >= 0 and b1 >= 0:
                r = r1 * 17
                g = g1 * 17
                b = b1 * 17
                return 1
        return 0

    if str_starts_with(t, "rgb(") == 1 and str_ends_with(t, ")") == 1:
        inner := substring(t, 4, len(t) - 5)
        // Split by ','
        parts := vector[int]()
        mut start := 0
        mut i := 0
        while i < len(inner):
            if byte_at(inner, i) == 44:
                list_push(parts, css_parse_int_prefix(substring(inner, start, i - start)))
                start = i + 1
            i = i + 1
        list_push(parts, css_parse_int_prefix(substring(inner, start, len(inner) - start)))
        if list_size(parts) >= 3:
            r = parts[(0)]
            g = parts[(1)]
            b = parts[(2)]
            return 1
        return 0

    // Named CSS colors
    if t == "black": r = 0; g = 0; b = 0; return 1
    if t == "white": r = 255; g = 255; b = 255; return 1
    if t == "red": r = 220; g = 38; b = 38; return 1
    if t == "green": r = 22; g = 163; b = 74; return 1
    if t == "blue": r = 37; g = 99; b = 235; return 1
    if t == "navy": r = 30; g = 58; b = 138; return 1
    if t == "teal": r = 13; g = 148; b = 136; return 1
    if t == "purple": r = 147; g = 51; b = 234; return 1
    if t == "orange": r = 234; g = 88; b = 12; return 1
    if t == "gold" or t == "yellow": r = 202; g = 138; b = 4; return 1
    if t == "gray" or t == "grey": r = 107; g = 114; b = 128; return 1
    if t == "lightgray" or t == "lightgrey": r = 229; g = 231; b = 235; return 1
    if t == "darkgray" or t == "darkgrey": r = 55; g = 65; b = 81; return 1
    if t == "slate": r = 71; g = 85; b = 105; return 1
    return 0

fn css_split_ws(s: string) -> vector[string]:
    out := vector[string]()
    n := len(s)
    mut i := 0
    while i < n:
        while i < n and (byte_at(s, i) == 32 or byte_at(s, i) == 9 or byte_at(s, i) == 10 or byte_at(s, i) == 13):
            i = i + 1
        if i >= n:
            break
        start := i
        while i < n and byte_at(s, i) != 32 and byte_at(s, i) != 9 and byte_at(s, i) != 10 and byte_at(s, i) != 13:
            i = i + 1
        list_push(out, substring(s, start, i - start))
    return out

fn css_apply_box_shorthand(val: string, base_pt: int, &top: int, &right: int, &bottom: int, &left: int):
    parts := css_split_ws(val)
    np := list_size(parts)
    if np == 1:
        v := css_parse_length_pt(parts[(0)], base_pt)
        top = v; right = v; bottom = v; left = v
    elif np == 2:
        v1 := css_parse_length_pt(parts[(0)], base_pt)
        v2 := css_parse_length_pt(parts[(1)], base_pt)
        top = v1; bottom = v1; right = v2; left = v2
    elif np == 3:
        top = css_parse_length_pt(parts[(0)], base_pt)
        v2 := css_parse_length_pt(parts[(1)], base_pt)
        right = v2; left = v2
        bottom = css_parse_length_pt(parts[(2)], base_pt)
    elif np >= 4:
        top = css_parse_length_pt(parts[(0)], base_pt)
        right = css_parse_length_pt(parts[(1)], base_pt)
        bottom = css_parse_length_pt(parts[(2)], base_pt)
        left = css_parse_length_pt(parts[(3)], base_pt)

fn css_parse_border(val: string, &w_x10: int, &r: int, &g: int, &b: int):
    t := p_to_lower(str_trim(val))
    if t == "none" or t == "0":
        w_x10 = 0
        return
    parts := css_split_ws(t)
    w_x10 = 10
    mut i := 0
    while i < list_size(parts):
        p := parts[(i)]
        if str_ends_with(p, "px") == 1 or str_ends_with(p, "pt") == 1:
            pt := css_parse_length_pt(p, 11)
            if pt < 1:
                w_x10 = 6
            else:
                w_x10 = pt * 10
        elif p != "solid" and p != "dashed" and p != "dotted":
            mut cr := r
            mut cg := g
            mut cb := b
            if css_parse_color(p, cr, cg, cb) == 1:
                r = cr; g = cg; b = cb
        i = i + 1

fn css_apply_decls(&st: CssStyle, decls: string, base_pt: int):
    n := len(decls)
    mut start := 0
    mut i := 0
    while i <= n:
        if i == n or byte_at(decls, i) == 59:
            item := str_trim(substring(decls, start, i - start))
            start = i + 1
            if item != "":
                mut colon := -1
                mut k := 0
                while k < len(item):
                    if byte_at(item, k) == 58:
                        colon = k
                        break
                    k = k + 1
                if colon > 0:
                    prop := p_to_lower(str_trim(substring(item, 0, colon)))
                    val := str_trim(substring(item, colon + 1, len(item) - colon - 1))
                    if prop == "color":
                        mut r := 0; mut g := 0; mut b := 0
                        if css_parse_color(val, r, g, b) == 1:
                            st.has_color = 1; st.fg_r = r; st.fg_g = g; st.fg_b = b
                    elif prop == "background" or prop == "background-color":
                        mut r := 0; mut g := 0; mut b := 0
                        if css_parse_color(val, r, g, b) == 1:
                            st.has_bg = 1; st.bg_r = r; st.bg_g = g; st.bg_b = b
                    elif prop == "font-size":
                        fs := css_parse_length_pt(val, base_pt)
                        if fs > 0:
                            st.font_size = fs
                    elif prop == "font-weight":
                        lv := p_to_lower(val)
                        if lv == "bold" or lv == "bolder" or css_parse_int_prefix(lv) >= 600:
                            st.font_bold = 1
                        else:
                            st.font_bold = 0
                    elif prop == "font-style":
                        lv := p_to_lower(val)
                        if lv == "italic" or lv == "oblique":
                            st.font_italic = 1
                        else:
                            st.font_italic = 0
                    elif prop == "font-family":
                        lv := p_to_lower(val)
                        if str_contains(lv, "mono") == 1 or str_contains(lv, "courier") == 1 or str_contains(lv, "consolas") == 1:
                            st.font_mono = 1
                        else:
                            st.font_mono = 0
                    elif prop == "text-align":
                        lv := p_to_lower(val)
                        if lv == "center":
                            st.text_align = 1
                        elif lv == "right":
                            st.text_align = 2
                        else:
                            st.text_align = 0
                    elif prop == "text-transform":
                        lv := p_to_lower(val)
                        if lv == "uppercase":
                            st.text_transform = 1
                        elif lv == "lowercase":
                            st.text_transform = 2
                        else:
                            st.text_transform = 0
                    elif prop == "text-decoration":
                        lv := p_to_lower(val)
                        if str_contains(lv, "underline") == 1:
                            st.text_underline = 1
                        else:
                            st.text_underline = 0
                    elif prop == "padding":
                        mut pt := 0; mut pr := 0; mut pb := 0; mut pl := 0
                        css_apply_box_shorthand(val, base_pt, pt, pr, pb, pl)
                        st.pad_top = pt; st.pad_right = pr; st.pad_bottom = pb; st.pad_left = pl
                    elif prop == "padding-top":
                        st.pad_top = css_parse_length_pt(val, base_pt)
                    elif prop == "padding-right":
                        st.pad_right = css_parse_length_pt(val, base_pt)
                    elif prop == "padding-bottom":
                        st.pad_bottom = css_parse_length_pt(val, base_pt)
                    elif prop == "padding-left":
                        st.pad_left = css_parse_length_pt(val, base_pt)
                    elif prop == "margin":
                        mut mt := 0; mut mr := 0; mut mb := 0; mut ml := 0
                        css_apply_box_shorthand(val, base_pt, mt, mr, mb, ml)
                        st.mar_top = mt; st.mar_right = mr; st.mar_bottom = mb; st.mar_left = ml
                    elif prop == "margin-top":
                        st.mar_top = css_parse_length_pt(val, base_pt)
                    elif prop == "margin-bottom":
                        st.mar_bottom = css_parse_length_pt(val, base_pt)
                    elif prop == "margin-left":
                        st.mar_left = css_parse_length_pt(val, base_pt)
                    elif prop == "margin-right":
                        st.mar_right = css_parse_length_pt(val, base_pt)
                    elif prop == "border":
                        mut bw := 0; mut br := st.bd_r; mut bg := st.bd_g; mut bb := st.bd_b
                        css_parse_border(val, bw, br, bg, bb)
                        st.border_w = bw; st.bd_r = br; st.bd_g = bg; st.bd_b = bb
                    elif prop == "border-left":
                        mut bw := 0; mut br := st.bd_r; mut bg := st.bd_g; mut bb := st.bd_b
                        css_parse_border(val, bw, br, bg, bb)
                        st.border_left_w = bw; st.bd_r = br; st.bd_g = bg; st.bd_b = bb
                    elif prop == "border-bottom":
                        mut bw := 0; mut br := st.bd_r; mut bg := st.bd_g; mut bb := st.bd_b
                        css_parse_border(val, bw, br, bg, bb)
                        st.border_bottom_w = bw; st.bd_r = br; st.bd_g = bg; st.bd_b = bb
                    elif prop == "border-radius":
                        st.border_radius = css_parse_length_pt(val, base_pt)
                    elif prop == "line-height":
                        lh := css_parse_length_pt(val, base_pt)
                        if lh > 0:
                            st.line_height_x10 = lh * 10
                        else:
                            ip := css_parse_int_prefix(val)
                            if ip >= 1 and ip <= 4:
                                st.line_height_x10 = ip * 10
                    elif prop == "display":
                        if p_to_lower(val) == "flex":
                            st.display_flex = 1
                        else:
                            st.display_flex = 0
                    elif prop == "width":
                        if str_contains(val, "%") == 1:
                            wp := css_parse_int_prefix(val)
                            if wp > 0 and wp <= 100:
                                st.width_pct = wp
                    elif prop == "page-break-before" or prop == "break-before":
                        lv := p_to_lower(val)
                        if lv == "always" or lv == "page":
                            st.page_break_before = 1
                    elif prop == "page-break-after" or prop == "break-after":
                        lv := p_to_lower(val)
                        if lv == "always" or lv == "page":
                            st.page_break_after = 1
        i = i + 1

fn css_strip_comments(css_src: string) -> string:
    n := len(css_src)
    sb := strbuf_new(n + 8)
    mut i := 0
    while i < n:
        if i + 1 < n and byte_at(css_src, i) == 47 and byte_at(css_src, i + 1) == 42:
            i = i + 2
            while i + 1 < n and (byte_at(css_src, i) != 42 or byte_at(css_src, i + 1) != 47):
                i = i + 1
            i = i + 2
            continue
        strbuf_push_char(sb, byte_at(css_src, i))
        i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn css_parse_stylesheet(css_raw: string) -> CssSheet:
    sheet := CssSheet()
    sheet.rules = vector[CssRule]()
    clean := css_strip_comments(css_raw)
    n := len(clean)
    mut i := 0
    while i < n:
        // Find '{'
        mut open_b := i
        while open_b < n and byte_at(clean, open_b) != 123:
            open_b = open_b + 1
        if open_b >= n:
            break
        sel_raw := str_trim(substring(clean, i, open_b - i))
        mut close_b := open_b + 1
        mut depth := 1
        while close_b < n and depth > 0:
            c := byte_at(clean, close_b)
            if c == 123:
                depth = depth + 1
            elif c == 125:
                depth = depth - 1
                if depth == 0:
                    break
            close_b = close_b + 1
        decls := str_trim(substring(clean, open_b + 1, close_b - open_b - 1))
        i = close_b + 1

        if p_to_lower(sel_raw) == "@page":
            // Parse @page size & margin
            mut s_start := 0
            mut k := 0
            while k <= len(decls):
                if k == len(decls) or byte_at(decls, k) == 59:
                    it := str_trim(substring(decls, s_start, k - s_start))
                    s_start = k + 1
                    mut col := -1
                    mut m := 0
                    while m < len(it):
                        if byte_at(it, m) == 58:
                            col = m
                            break
                        m = m + 1
                    if col > 0:
                        kp := p_to_lower(str_trim(substring(it, 0, col)))
                        vp := p_to_lower(str_trim(substring(it, col + 1, len(it) - col - 1)))
                        if kp == "size":
                            if str_contains(vp, "letter") == 1:
                                sheet.page_size = "letter"
                            elif str_contains(vp, "legal") == 1:
                                sheet.page_size = "legal"
                            elif str_contains(vp, "a4") == 1:
                                sheet.page_size = "a4"
                            if str_contains(vp, "landscape") == 1:
                                sheet.page_landscape = 1
                        elif kp == "margin":
                            mg := css_parse_length_pt(vp, 11)
                            if mg >= 12 and mg <= 144:
                                sheet.page_margin = mg
                k = k + 1
            continue

        // Handle comma-separated selectors: h1, h2 { ... }
        mut s_pos := 0
        mut si := 0
        while si <= len(sel_raw):
            if si == len(sel_raw) or byte_at(sel_raw, si) == 44:
                one_sel := p_to_lower(str_trim(substring(sel_raw, s_pos, si - s_pos)))
                s_pos = si + 1
                if one_sel != "":
                    list_push(sheet.rules, CssRule(selector=one_sel, decls=decls))
            si = si + 1
    return sheet

fn css_selector_matches(sel: string, tag: string, classes: vector[string], elem_id: string) -> int:
    // Support: tag, .class, #id, tag.class, and simple ancestor/last-part like ".page h1" -> match last token
    parts := css_split_ws(sel)
    if list_size(parts) == 0:
        return 0
    last := parts[-1]
    if str_starts_with(last, ".") == 1:
        cls_name := substring(last, 1, len(last) - 1)
        mut ci := 0
        while ci < list_size(classes):
            if classes[(ci)] == cls_name:
                return 1
            ci = ci + 1
        return 0
    if str_starts_with(last, "#") == 1:
        id_name := substring(last, 1, len(last) - 1)
        if elem_id != "" and elem_id == id_name:
            return 1
        return 0
    // tag.class?
    mut dot := -1
    mut i := 0
    while i < len(last):
        if byte_at(last, i) == 46:
            dot = i
            break
        i = i + 1
    if dot > 0:
        tpart := substring(last, 0, dot)
        cpart := substring(last, dot + 1, len(last) - dot - 1)
        if tpart != tag:
            return 0
        mut ci := 0
        while ci < list_size(classes):
            if classes[(ci)] == cpart:
                return 1
            ci = ci + 1
        return 0
    if last == tag:
        return 1
    return 0

fn css_inherit_style(parent: CssStyle) -> CssStyle:
    st := CssStyle()
    st.has_color = parent.has_color
    st.fg_r = parent.fg_r; st.fg_g = parent.fg_g; st.fg_b = parent.fg_b
    st.font_size = parent.font_size
    st.font_bold = parent.font_bold
    st.font_italic = parent.font_italic
    st.font_mono = parent.font_mono
    st.text_align = parent.text_align
    st.text_transform = parent.text_transform
    st.text_underline = parent.text_underline
    return st

fn css_resolve_style(sheet: CssSheet, parent: CssStyle, tag: string, class_attr: string, id_attr: string, inline_style: string, base_pt: int) -> CssStyle:
    st := css_inherit_style(parent)
    classes := css_split_ws(p_to_lower(class_attr))
    tid := p_to_lower(str_trim(id_attr))
    ttag := p_to_lower(tag)

    // Pass 1: tag rules
    mut ri := 0
    while ri < list_size(sheet.rules):
        r := sheet.rules[(ri)]
        if str_starts_with(r.selector, ".") == 0 and str_starts_with(r.selector, "#") == 0:
            if css_selector_matches(r.selector, ttag, classes, tid) == 1:
                css_apply_decls(st, r.decls, base_pt)
        ri = ri + 1

    // Pass 2: class rules
    ri = 0
    while ri < list_size(sheet.rules):
        r := sheet.rules[(ri)]
        if str_starts_with(r.selector, ".") == 1:
            if css_selector_matches(r.selector, ttag, classes, tid) == 1:
                css_apply_decls(st, r.decls, base_pt)
        ri = ri + 1

    // Pass 3: id rules
    ri = 0
    while ri < list_size(sheet.rules):
        r := sheet.rules[(ri)]
        if str_starts_with(r.selector, "#") == 1:
            if css_selector_matches(r.selector, ttag, classes, tid) == 1:
                css_apply_decls(st, r.decls, base_pt)
        ri = ri + 1

    // Pass 4: inline style="..."
    if inline_style != "":
        css_apply_decls(st, inline_style, base_pt)

    return st
