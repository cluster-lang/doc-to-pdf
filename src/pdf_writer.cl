// Pure Cluster PDF 1.4 writer engine (Type1 + TrueType TTF fonts, JPEG/RGB Image XObjects, xref).

import std.strbuf
import std.compress

extern fn fopen(path: ptr, mode: ptr) -> ptr
extern fn fwrite(buf: ptr, sz: int, cnt: int, fp: ptr) -> int
extern fn fclose(fp: ptr) -> int

model PdfImage:
    width: int := 0
    height: int := 0
    components: int := 3
    is_jpeg: int := 0
    is_flate: int := 0
    flate_params: string := ""
    data: string := ""
    alpha_data: string := ""

model PdfTtfFont:
    ps_name: string := "CustomFont"
    ascent: int := 800
    descent: int := -200
    cap_height: int := 700
    bbox_x0: int := -100
    bbox_y0: int := -250
    bbox_x1: int := 1000
    bbox_y1: int := 900
    widths: vector[int]
    ttf_bytes: string := ""
    cmap_off: int := 0
    hmtx_off: int := 0
    num_hmetrics: int := 0
    upm: int := 1000
    used_cps: vector[int]
    used_gids: vector[int]
    used_widths: vector[int]

model PdfLink:
    page_idx: int := 0
    x: int := 0
    y: int := 0
    w: int := 0
    h: int := 0
    url: string := ""

model PdfOutline:
    title: string := ""
    level: int := 1
    page_idx: int := 0
    y: int := 750

model PdfDoc:
    width: int := 595
    height: int := 842
    title: string := ""
    author: string := ""
    subject: string := ""
    keywords: string := ""
    pages: vector[StrBuf]
    images: vector[PdfImage]
    custom_fonts: vector[PdfTtfFont]
    links: vector[PdfLink]
    outlines: vector[PdfOutline]
    cur_page: int := -1
    compress: int := 1

fn pdf_new(w: int, h: int, title: string, author: string) -> PdfDoc:
    d := PdfDoc()
    d.width = w
    d.height = h
    d.title = title
    d.author = author
    d.pages = vector[StrBuf]()
    d.images = vector[PdfImage]()
    d.custom_fonts = vector[PdfTtfFont]()
    d.links = vector[PdfLink]()
    d.outlines = vector[PdfOutline]()
    d.cur_page = -1
    return d

fn pdf_add_link(&d: PdfDoc, x: int, y: int, w: int, h: int, url: string):
    if d.cur_page < 0 or url == "" or w <= 0 or h <= 0:
        return
    list_push(d.links, PdfLink(page_idx=d.cur_page, x=x, y=y, w=w, h=h, url=url))

fn pdf_add_link_on(&d: PdfDoc, page_idx: int, x: int, y: int, w: int, h: int, url: string):
    if page_idx < 0 or page_idx >= list_size(d.pages) or url == "" or w <= 0 or h <= 0:
        return
    list_push(d.links, PdfLink(page_idx=page_idx, x=x, y=y, w=w, h=h, url=url))

fn pdf_starts_with_page_tag(s: string) -> int:
    if len(s) < 6:
        return 0
    return if substring(s, 0, 6) == "#page:": 1 else: 0

fn pdf_parse_uint(s: string, fallback: int) -> int:
    n := len(s)
    if n == 0:
        return fallback
    mut i := 0
    mut val := 0
    while i < n:
        c := byte_at(s, i)
        if c >= 48 and c <= 57:
            val = val * 10 + (c - 48)
        else:
            return fallback
        i = i + 1
    return val

fn pdf_add_outline(&d: PdfDoc, title: string, level: int, y: int):
    if d.cur_page < 0 or title == "":
        return
    list_push(d.outlines, PdfOutline(title=title, level=level, page_idx=d.cur_page, y=y))

fn pdf_add_page(&d: PdfDoc) -> int:
    sb := strbuf_new(4096)
    list_push(d.pages, sb)
    d.cur_page = list_size(d.pages) - 1
    return d.cur_page

fn pdf_page_count(d: PdfDoc) -> int = list_size(d.pages)

fn pdf_add_image(&d: PdfDoc, img: PdfImage) -> int:
    list_push(d.images, img)
    return list_size(d.images)

fn pdf_add_ttf_font(&d: PdfDoc, fnt: PdfTtfFont) -> int:
    list_push(d.custom_fonts, fnt)
    return 4 + list_size(d.custom_fonts)

fn pdf_fmt_unit_255(v: int) -> string:
    mut c := v
    if c < 0:
        c = 0
    if c > 255:
        c = 255
    if c == 0:
        return "0"
    if c == 255:
        return "1"
    thousandths := (c * 1000 + 127) / 255
    if thousandths >= 1000:
        return "1"
    hundreds := thousandths / 100
    rem := thousandths % 100
    tens := rem / 10
    ones := rem % 10
    return "0." + to_text(hundreds) + to_text(tens) + to_text(ones)

fn pdf_emit(&d: PdfDoc, s: string):
    if d.cur_page < 0:
        return
    strbuf_push(d.pages[(d.cur_page)], s)

fn pdf_emit_on(&d: PdfDoc, page_idx: int, s: string):
    if page_idx < 0 or page_idx >= list_size(d.pages):
        return
    strbuf_push(d.pages[(page_idx)], s)

fn pdf_set_fill_rgb(&d: PdfDoc, r: int, g: int, b: int):
    if d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push(sb, pdf_fmt_unit_255(r))
    strbuf_push_char(sb, 32)
    strbuf_push(sb, pdf_fmt_unit_255(g))
    strbuf_push_char(sb, 32)
    strbuf_push(sb, pdf_fmt_unit_255(b))
    strbuf_push(sb, " rg\n")

fn pdf_set_stroke_rgb(&d: PdfDoc, r: int, g: int, b: int):
    if d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push(sb, pdf_fmt_unit_255(r))
    strbuf_push_char(sb, 32)
    strbuf_push(sb, pdf_fmt_unit_255(g))
    strbuf_push_char(sb, 32)
    strbuf_push(sb, pdf_fmt_unit_255(b))
    strbuf_push(sb, " RG\n")

fn pdf_set_fill_rgb_on(&d: PdfDoc, page_idx: int, r: int, g: int, b: int):
    pdf_emit_on(d, page_idx, pdf_fmt_unit_255(r) + " " + pdf_fmt_unit_255(g) + " " + pdf_fmt_unit_255(b) + " rg\n")

fn pdf_set_stroke_rgb_on(&d: PdfDoc, page_idx: int, r: int, g: int, b: int):
    pdf_emit_on(d, page_idx, pdf_fmt_unit_255(r) + " " + pdf_fmt_unit_255(g) + " " + pdf_fmt_unit_255(b) + " RG\n")

fn pdf_fill_rect(&d: PdfDoc, x: int, y: int, w: int, h: int):
    if d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push_int(sb, x)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, y)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, w)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, h)
    strbuf_push(sb, " re f\n")

fn pdf_stroke_rect(&d: PdfDoc, x: int, y: int, w: int, h: int, lw_x10: int):
    if d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push_int(sb, lw_x10 / 10)
    strbuf_push_char(sb, 46)
    strbuf_push_int(sb, lw_x10 % 10)
    strbuf_push(sb, " w ")
    strbuf_push_int(sb, x)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, y)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, w)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, h)
    strbuf_push(sb, " re S\n")

fn pdf_emit_round_rect_path(sb: StrBuf, x: int, y: int, w: int, h: int, r: int):
    mut rad := r
    if rad > w / 2: rad = w / 2
    if rad > h / 2: rad = h / 2
    if rad <= 0:
        strbuf_push_int(sb, x); strbuf_push_char(sb, 32)
        strbuf_push_int(sb, y); strbuf_push_char(sb, 32)
        strbuf_push_int(sb, w); strbuf_push_char(sb, 32)
        strbuf_push_int(sb, h); strbuf_push(sb, " re ")
        return
    k := (rad * 552) / 1000
    x0 := x; y0 := y; x1 := x + w; y1 := y + h
    strbuf_push_int(sb, x0 + rad); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0); strbuf_push(sb, " m ")
    strbuf_push_int(sb, x1 - rad); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0); strbuf_push(sb, " l ")
    strbuf_push_int(sb, x1 - rad + k); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x1); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0 + rad - k); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x1); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0 + rad); strbuf_push(sb, " c ")
    strbuf_push_int(sb, x1); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1 - rad); strbuf_push(sb, " l ")
    strbuf_push_int(sb, x1); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1 - rad + k); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x1 - rad + k); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x1 - rad); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1); strbuf_push(sb, " c ")
    strbuf_push_int(sb, x0 + rad); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1); strbuf_push(sb, " l ")
    strbuf_push_int(sb, x0 + rad - k); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x0); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1 - rad + k); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x0); strbuf_push_char(sb, 32); strbuf_push_int(sb, y1 - rad); strbuf_push(sb, " c ")
    strbuf_push_int(sb, x0); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0 + rad); strbuf_push(sb, " l ")
    strbuf_push_int(sb, x0); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0 + rad - k); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x0 + rad - k); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0); strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x0 + rad); strbuf_push_char(sb, 32); strbuf_push_int(sb, y0); strbuf_push(sb, " c ")

fn pdf_fill_round_rect(&d: PdfDoc, x: int, y: int, w: int, h: int, r: int):
    if d.cur_page < 0:
        return
    if r <= 0:
        pdf_fill_rect(d, x, y, w, h)
        return
    sb := d.pages[(d.cur_page)]
    pdf_emit_round_rect_path(sb, x, y, w, h, r)
    strbuf_push(sb, "f\n")

fn pdf_stroke_round_rect(&d: PdfDoc, x: int, y: int, w: int, h: int, r: int, lw_x10: int):
    if d.cur_page < 0:
        return
    if r <= 0:
        pdf_stroke_rect(d, x, y, w, h, lw_x10)
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push_int(sb, lw_x10 / 10)
    strbuf_push_char(sb, 46)
    strbuf_push_int(sb, lw_x10 % 10)
    strbuf_push(sb, " w ")
    pdf_emit_round_rect_path(sb, x, y, w, h, r)
    strbuf_push(sb, "S\n")

fn pdf_draw_line(&d: PdfDoc, x1: int, y1: int, x2: int, y2: int, lw_x10: int):
    if d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push_int(sb, lw_x10 / 10)
    strbuf_push_char(sb, 46)
    strbuf_push_int(sb, lw_x10 % 10)
    strbuf_push(sb, " w ")
    strbuf_push_int(sb, x1)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, y1)
    strbuf_push(sb, " m ")
    strbuf_push_int(sb, x2)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, y2)
    strbuf_push(sb, " l S\n")

fn pdf_draw_line_on(&d: PdfDoc, page_idx: int, x1: int, y1: int, x2: int, y2: int, lw_x10: int):
    lw_str := to_text(lw_x10 / 10) + "." + to_text(lw_x10 % 10)
    pdf_emit_on(d, page_idx, lw_str + " w " + to_text(x1) + " " + to_text(y1) + " m " + to_text(x2) + " " + to_text(y2) + " l S\n")

fn pdf_draw_image(&d: PdfDoc, img_idx: int, x: int, y: int, w: int, h: int):
    if d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    strbuf_push(sb, "q ")
    strbuf_push_int(sb, w)
    strbuf_push(sb, " 0 0 ")
    strbuf_push_int(sb, h)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, x)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, y)
    strbuf_push(sb, " cm /Im")
    strbuf_push_int(sb, img_idx)
    strbuf_push(sb, " Do Q\n")

fn pdf_sanitize_text(s: string) -> string:
    n := len(s)
    sb := strbuf_new(n + 16)
    mut i := 0
    while i < n:
        b0 := byte_at(s, i)
        if b0 < 128:
            if b0 >= 32 or b0 == 9:
                if b0 == 9:
                    strbuf_push(sb, "    ")
                else:
                    strbuf_push_char(sb, b0)
            i = i + 1
        elif b0 == 194 and i + 1 < n:
            b1 := byte_at(s, i + 1)
            if b1 == 160:
                strbuf_push_char(sb, 32)
            elif b1 == 169:
                strbuf_push(sb, "(c)")
            elif b1 == 174:
                strbuf_push(sb, "(R)")
            elif b1 == 183:
                strbuf_push_char(sb, 45)
            else:
                strbuf_push_char(sb, 32)
            i = i + 2
        elif b0 == 195 and i + 1 < n:
            b1 := byte_at(s, i + 1)
            strbuf_push_char(sb, b1 + 64)
            i = i + 2
        elif b0 == 226 and i + 2 < n:
            b1 := byte_at(s, i + 1)
            b2 := byte_at(s, i + 2)
            if b1 == 128 and (b2 == 147 or b2 == 148):
                if b2 == 148:
                    strbuf_push(sb, "--")
                else:
                    strbuf_push_char(sb, 45)
            elif b1 == 128 and (b2 == 152 or b2 == 153):
                strbuf_push_char(sb, 39)
            elif b1 == 128 and (b2 == 156 or b2 == 157):
                strbuf_push_char(sb, 34)
            elif b1 == 128 and b2 == 162:
                strbuf_push_char(sb, 42)
            elif b1 == 128 and b2 == 166:
                strbuf_push(sb, "...")
            elif b1 == 134 and b2 == 146:
                strbuf_push(sb, "->")
            else:
                strbuf_push_char(sb, 45)
            i = i + 3
        elif b0 >= 240 and i + 3 < n:
            strbuf_push_char(sb, 32)
            i = i + 4
        elif b0 >= 224 and i + 2 < n:
            strbuf_push_char(sb, 32)
            i = i + 3
        elif b0 >= 192 and i + 1 < n:
            strbuf_push_char(sb, 32)
            i = i + 2
        else:
            i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn pdf_escape_literal(s: string) -> string:
    clean := pdf_sanitize_text(s)
    n := len(clean)
    sb := strbuf_new(n + 8)
    mut i := 0
    while i < n:
        c := byte_at(clean, i)
        if c == 40 or c == 41 or c == 92:
            strbuf_push_char(sb, 92)
            strbuf_push_char(sb, c)
        else:
            strbuf_push_char(sb, c)
        i = i + 1
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn pdf_u16be(s: string, o: int) -> int:
    if o < 0 or o + 1 >= len(s):
        return 0
    return byte_at(s, o) * 256 + byte_at(s, o + 1)

fn pdf_s16be(s: string, o: int) -> int:
    u := pdf_u16be(s, o)
    if u >= 32768:
        return u - 65536
    return u

fn pdf_u32be(s: string, o: int) -> int:
    if o < 0 or o + 3 >= len(s):
        return 0
    return byte_at(s, o) * 16777216 + byte_at(s, o + 1) * 65536 + byte_at(s, o + 2) * 256 + byte_at(s, o + 3)

fn pdf_utf8_next(s: string, &pos: int) -> int:
    n := len(s)
    if pos >= n:
        return 0
    b0 := byte_at(s, pos)
    if b0 < 128:
        pos = pos + 1
        return b0
    if (b0 & 224) == 192 and pos + 1 < n:
        b1 := byte_at(s, pos + 1) & 63
        pos = pos + 2
        return ((b0 & 31) << 6) | b1
    if (b0 & 240) == 224 and pos + 2 < n:
        b1 := byte_at(s, pos + 1) & 63
        b2 := byte_at(s, pos + 2) & 63
        pos = pos + 3
        return ((b0 & 15) << 12) | (b1 << 6) | b2
    if (b0 & 248) == 240 and pos + 3 < n:
        b1 := byte_at(s, pos + 1) & 63
        b2 := byte_at(s, pos + 2) & 63
        b3 := byte_at(s, pos + 3) & 63
        pos = pos + 4
        return ((b0 & 7) << 18) | (b1 << 12) | (b2 << 6) | b3
    pos = pos + 1
    return 32

fn pdf_ttf_cmap_lookup(raw: string, cmap_off: int, cp: int) -> int:
    if cmap_off <= 0 or cmap_off + 4 > len(raw):
        return 0
    num_sub := pdf_u16be(raw, cmap_off + 2)
    mut fmt4_off := 0
    mut i := 0
    while i < num_sub:
        rec := cmap_off + 4 + i * 8
        if rec + 8 > len(raw):
            break
        pid := pdf_u16be(raw, rec)
        eid := pdf_u16be(raw, rec + 2)
        sub_off := cmap_off + pdf_u32be(raw, rec + 4)
        if sub_off + 2 <= len(raw) and pdf_u16be(raw, sub_off) == 4:
            if (pid == 3 and eid == 1) or pid == 0 or fmt4_off == 0:
                fmt4_off = sub_off
        i = i + 1
    if fmt4_off == 0 or fmt4_off + 14 > len(raw):
        return 0
    seg_count := pdf_u16be(raw, fmt4_off + 6) / 2
    end_off := fmt4_off + 14
    start_off := end_off + seg_count * 2 + 2
    delta_off := start_off + seg_count * 2
    range_off := delta_off + seg_count * 2
    mut s := 0
    while s < seg_count:
        ec := pdf_u16be(raw, end_off + s * 2)
        if cp <= ec:
            sc := pdf_u16be(raw, start_off + s * 2)
            if cp >= sc:
                delta := pdf_s16be(raw, delta_off + s * 2)
                ro := pdf_u16be(raw, range_off + s * 2)
                if ro == 0:
                    return (cp + delta) & 65535
                g_addr := range_off + s * 2 + ro + (cp - sc) * 2
                gid := pdf_u16be(raw, g_addr)
                if gid == 0:
                    return 0
                return (gid + delta) & 65535
            return 0
        s = s + 1
    return 0

fn pdf_ttf_gid_width(&f: PdfTtfFont, cp: int, &out_w: int) -> int:
    mut i := 0
    while i < list_size(f.used_cps):
        if f.used_cps[(i)] == cp:
            out_w = f.used_widths[(i)]
            return f.used_gids[(i)]
        i = i + 1
    gid := if f.cmap_off > 0: pdf_ttf_cmap_lookup(f.ttf_bytes, f.cmap_off, cp) else: 0
    mut m_idx := gid
    if m_idx >= f.num_hmetrics and f.num_hmetrics > 0:
        m_idx = f.num_hmetrics - 1
    mut adv := 550
    if f.num_hmetrics > 0 and f.hmtx_off + m_idx * 4 + 2 <= len(f.ttf_bytes):
        adv = (pdf_u16be(f.ttf_bytes, f.hmtx_off + m_idx * 4) * 1000) / f.upm
    list_push(f.used_cps, cp)
    list_push(f.used_gids, gid)
    list_push(f.used_widths, adv)
    out_w = adv
    return gid

fn pdf_hex4(v: int) -> string:
    hx := "0123456789ABCDEF"
    sb := strbuf_new(8)
    strbuf_push_char(sb, byte_at(hx, (v >> 12) & 15))
    strbuf_push_char(sb, byte_at(hx, (v >> 8) & 15))
    strbuf_push_char(sb, byte_at(hx, (v >> 4) & 15))
    strbuf_push_char(sb, byte_at(hx, v & 15))
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn pdf_ttf_encode_hex(&f: PdfTtfFont, text: string) -> string:
    hx := "0123456789ABCDEF"
    n := len(text)
    sb := strbuf_new(n * 4 + 4)
    mut pos := 0
    while pos < n:
        cp := pdf_utf8_next(text, pos)
        mut w := 550
        gid := pdf_ttf_gid_width(f, cp, w)
        strbuf_push_char(sb, byte_at(hx, (gid >> 12) & 15))
        strbuf_push_char(sb, byte_at(hx, (gid >> 8) & 15))
        strbuf_push_char(sb, byte_at(hx, (gid >> 4) & 15))
        strbuf_push_char(sb, byte_at(hx, gid & 15))
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn pdf_draw_text(&d: PdfDoc, font_id: int, size: int, x: int, y: int, text: string):
    if text == "" or d.cur_page < 0:
        return
    sb := d.pages[(d.cur_page)]
    if font_id >= 5:
        cf_idx := font_id - 5
        if cf_idx >= 0 and cf_idx < list_size(d.custom_fonts):
            hex_str := pdf_ttf_encode_hex(d.custom_fonts[(cf_idx)], text)
            strbuf_push(sb, "BT /F")
            strbuf_push_int(sb, font_id)
            strbuf_push_char(sb, 32)
            strbuf_push_int(sb, size)
            strbuf_push(sb, " Tf ")
            strbuf_push_int(sb, x)
            strbuf_push_char(sb, 32)
            strbuf_push_int(sb, y)
            strbuf_push(sb, " Td <")
            strbuf_push(sb, hex_str)
            strbuf_push(sb, "> Tj ET\n")
            return
    esc := pdf_escape_literal(text)
    strbuf_push(sb, "BT /F")
    strbuf_push_int(sb, font_id)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, size)
    strbuf_push(sb, " Tf ")
    strbuf_push_int(sb, x)
    strbuf_push_char(sb, 32)
    strbuf_push_int(sb, y)
    strbuf_push(sb, " Td (")
    strbuf_push(sb, esc)
    strbuf_push(sb, ") Tj ET\n")

fn pdf_draw_text_on(&d: PdfDoc, page_idx: int, font_id: int, size: int, x: int, y: int, text: string):
    if text == "":
        return
    esc := pdf_escape_literal(text)
    pdf_emit_on(d, page_idx, "BT /F" + to_text(font_id) + " " + to_text(size) + " Tf " + to_text(x) + " " + to_text(y) + " Td (" + esc + ") Tj ET\n")

fn pdf_draw_watermark_on(&d: PdfDoc, page_idx: int, text: string, page_w: int, page_h: int):
    if text == "" or page_idx < 0 or page_idx >= list_size(d.pages):
        return
    esc := pdf_escape_literal(text)
    mut sz := 54
    if len(text) > 12:
        sz = 38
    if len(text) > 20:
        sz = 28
    tw := (len(text) * sz * 6) / 10
    diag_shift := (tw * 707) / 2000
    cx := page_w / 2 - diag_shift
    cy := page_h / 2 - diag_shift
    pdf_emit_on(d, page_idx, "q 0.870 0.880 0.900 rg BT /F2 " + to_text(sz) + " Tf 0.707 0.707 -0.707 0.707 " + to_text(cx) + " " + to_text(cy) + " Tm (" + esc + ") Tj ET Q\n")

fn pdf_char_width_em(font_id: int, ch: int) -> int:
    if font_id == 4:
        return 600
    if font_id == 2:
        if ch == 32:
            return 278
        if ch == 105 or ch == 108 or ch == 106 or ch == 73:
            return 278
        if ch == 102 or ch == 116 or ch == 114:
            return 360
        if ch == 109 or ch == 119 or ch == 77 or ch == 87:
            return 889
        if ch >= 65 and ch <= 90:
            return 722
        if ch >= 97 and ch <= 122:
            return 580
        if ch >= 48 and ch <= 57:
            return 556
        if ch == 46 or ch == 44 or ch == 58 or ch == 59:
            return 278
        return 520
    if ch == 32:
        return 278
    if ch == 105 or ch == 108 or ch == 73 or ch == 106:
        return 240
    if ch == 102 or ch == 116 or ch == 114:
        return 320
    if ch == 109 or ch == 119 or ch == 77 or ch == 87:
        return 820
    if ch >= 65 and ch <= 90:
        return 680
    if ch >= 97 and ch <= 122:
        return 525
    if ch >= 48 and ch <= 57:
        return 556
    if ch == 46 or ch == 44 or ch == 58 or ch == 59 or ch == 39 or ch == 33:
        return 278
    if ch == 40 or ch == 41 or ch == 91 or ch == 93:
        return 333
    if ch == 45:
        return 333
    return 500

fn pdf_measure_text_pt_x10(font_id: int, size: int, text: string) -> int:
    clean := pdf_sanitize_text(text)
    n := len(clean)
    mut em_sum := 0
    mut i := 0
    while i < n:
        em_sum = em_sum + pdf_char_width_em(font_id, byte_at(clean, i))
        i = i + 1
    return (em_sum * size) / 100

fn pdf_measure_doc_text_pt_x10(&d: PdfDoc, font_id: int, size: int, text: string) -> int:
    if font_id <= 4:
        return pdf_measure_text_pt_x10(font_id, size, text)
    cf_idx := font_id - 5
    if cf_idx < 0 or cf_idx >= list_size(d.custom_fonts):
        return pdf_measure_text_pt_x10(1, size, text)
    n := len(text)
    mut pos := 0
    mut em_sum := 0
    while pos < n:
        cp := pdf_utf8_next(text, pos)
        mut w := 550
        pdf_ttf_gid_width(d.custom_fonts[(cf_idx)], cp, w)
        em_sum = em_sum + w
    return (em_sum * size) / 100

fn pdf_pad10(v: int) -> string:
    mut s := to_text(v)
    while len(s) < 10:
        s = "0" + s
    return s

fn pdf_append_obj(&out: StrBuf, &offsets: vector[int], body: string) -> int:
    list_push(offsets, out.len)
    obj_id := list_size(offsets)
    strbuf_push(out, to_text(obj_id) + " 0 obj\n")
    strbuf_push(out, body)
    strbuf_push(out, "\nendobj\n")
    return obj_id

fn pdf_write_binary_file(path: string, buf: ptr, n: int) -> int:
    fp := fopen(str_cstr(path), str_cstr("wb"))
    if fp == null:
        return -1
    mut ok := 0
    if n > 0:
        written := fwrite(buf, 1, n, fp)
        if written == n:
            ok = 1
    else:
        ok = 1
    fclose(fp)
    if ok == 0:
        return -1
    return 0

fn pdf_stream_write_bytes(fp: ptr, buf: ptr, n: int, &written_total: int) -> int:
    if n <= 0:
        return 0
    w := fwrite(buf, 1, n, fp)
    if w != n:
        return -1
    written_total = written_total + n
    return 0

fn pdf_stream_write_str(fp: ptr, s: string, &written_total: int) -> int:
    n := len(s)
    if n <= 0:
        return 0
    return pdf_stream_write_bytes(fp, str_cstr(s), n, written_total)

fn pdf_stream_append_obj(fp: ptr, &offsets: vector[int], &written_total: int, body: string) -> int:
    list_push(offsets, written_total)
    obj_id := list_size(offsets)
    hdr := to_text(obj_id) + " 0 obj\n"
    if pdf_stream_write_str(fp, hdr, written_total) < 0:
        return -1
    if pdf_stream_write_str(fp, body, written_total) < 0:
        return -1
    if pdf_stream_write_str(fp, "\nendobj\n", written_total) < 0:
        return -1
    return obj_id

fn pdf_zlib_compress_ptr(p: ptr, n: int, &out_len: int) -> ptr:
    out_len = 0
    if n <= 0:
        return null
    mut zlen := 0
    zbuf := zlib_compress_ptr(p, n, zlen)
    if zbuf == null:
        return null
    if zlen <= 0 or zlen >= n:
        mem_free(zbuf)
        return null
    out_len = zlen
    return zbuf

fn pdf_write(&d: PdfDoc, path: string) -> int:
    n_pages := list_size(d.pages)
    if n_pages == 0:
        pdf_add_page(d)
    total_pages := list_size(d.pages)
    n_imgs := list_size(d.images)
    n_cfonts := list_size(d.custom_fonts)
    n_links := list_size(d.links)
    n_outlines := list_size(d.outlines)

    fp := fopen(str_cstr(path), str_cstr("wb"))
    if fp == null:
        mut pi := 0
        while pi < total_pages:
            strbuf_free(d.pages[(pi)])
            pi = pi + 1
        return -1

    mut out_pos := 0
    offsets := vector[int]()

    pdf_stream_write_str(fp, "%PDF-1.4\n", out_pos)

    // Precompute object IDs:
    // 1 = Catalog, 2 = Pages, 3..6 = F1..F4, 7 = Info
    // Custom fonts: 5 objs each starting at 8
    // Images: 1 obj each (+1 obj when alpha_data != "" for /SMask)
    // Pages: 2 objs each
    // Links: 1 obj each
    // Outlines: 1 + n_outlines objs
    cfont_base := 8
    img_base := cfont_base + n_cfonts * 5
    mut total_img_objs := 0
    img_main_objs := vector[int]()
    img_smask_objs := vector[int]()
    mut im_k := 0
    while im_k < n_imgs:
        list_push(img_main_objs, img_base + total_img_objs)
        total_img_objs = total_img_objs + 1
        if d.images[(im_k)].alpha_data != "":
            list_push(img_smask_objs, img_base + total_img_objs)
            total_img_objs = total_img_objs + 1
        else:
            list_push(img_smask_objs, 0)
        im_k = im_k + 1
    page_base := img_base + total_img_objs
    link_base := page_base + total_pages * 2
    outline_base := link_base + n_links

    // Obj 1: Catalog
    mut cat_dict := "<< /Type /Catalog /Pages 2 0 R"
    if n_outlines > 0:
        cat_dict = cat_dict + " /Outlines " + to_text(outline_base) + " 0 R /PageMode /UseOutlines"
    cat_dict = cat_dict + " >>"
    pdf_stream_append_obj(fp, offsets, out_pos, cat_dict)

    // Obj 2: Pages
    mut kids := "["
    mut p := 0
    while p < total_pages:
        page_obj := page_base + p * 2
        if p > 0:
            kids = kids + " "
        kids = kids + to_text(page_obj) + " 0 R"
        p = p + 1
    kids = kids + "]"
    pdf_stream_append_obj(fp, offsets, out_pos, "<< /Type /Pages /Kids " + kids + " /Count " + to_text(total_pages) + " >>")

    // Obj 3..6: Standard Type1 Fonts
    pdf_stream_append_obj(fp, offsets, out_pos, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
    pdf_stream_append_obj(fp, offsets, out_pos, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>")
    pdf_stream_append_obj(fp, offsets, out_pos, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Oblique /Encoding /WinAnsiEncoding >>")
    pdf_stream_append_obj(fp, offsets, out_pos, "<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>")

    // Obj 7: Info
    mut info_str := "<< /Producer (cluster-pdf 1.2 - Pure Cluster) /Creator (cluster-pdf 1.2)"
    if d.title != "":
        info_str = info_str + " /Title (" + pdf_escape_literal(d.title) + ")"
    if d.author != "":
        info_str = info_str + " /Author (" + pdf_escape_literal(d.author) + ")"
    if d.subject != "":
        info_str = info_str + " /Subject (" + pdf_escape_literal(d.subject) + ")"
    if d.keywords != "":
        info_str = info_str + " /Keywords (" + pdf_escape_literal(d.keywords) + ")"
    info_str = info_str + " >>"
    pdf_stream_append_obj(fp, offsets, out_pos, info_str)

    // Custom TrueType Fonts (/F5, /F6, ...) as Type0 + CIDFontType2 + Identity-H + ToUnicode
    mut font_res := "/F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R"
    mut fi := 0
    while fi < n_cfonts:
        cf := d.custom_fonts[(fi)]
        f_obj := cfont_base + fi * 5
        cid_obj := f_obj + 1
        fd_obj := f_obj + 2
        ff_obj := f_obj + 3
        tou_obj := f_obj + 4
        slot_id := 5 + fi
        font_res = font_res + " /F" + to_text(slot_id) + " " + to_text(f_obj) + " 0 R"

        f_dict := "<< /Type /Font /Subtype /Type0 /BaseFont /" + cf.ps_name + " /Encoding /Identity-H /DescendantFonts [" + to_text(cid_obj) + " 0 R] /ToUnicode " + to_text(tou_obj) + " 0 R >>"
        pdf_stream_append_obj(fp, offsets, out_pos, f_dict)

        wsb := strbuf_new(1024)
        strbuf_push(wsb, "[")
        mut wi := 0
        while wi < list_size(cf.used_gids):
            if wi > 0:
                strbuf_push_char(wsb, 32)
            strbuf_push_int(wsb, cf.used_gids[(wi)])
            strbuf_push(wsb, " [")
            strbuf_push_int(wsb, cf.used_widths[(wi)])
            strbuf_push(wsb, "]")
            wi = wi + 1
        strbuf_push(wsb, "]")
        widths_str := strbuf_finish(wsb)
        strbuf_free(wsb)

        cid_dict := "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /" + cf.ps_name + " /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor " + to_text(fd_obj) + " 0 R /DW 550 /W " + widths_str + " /CIDToGIDMap /Identity >>"
        pdf_stream_append_obj(fp, offsets, out_pos, cid_dict)

        fd_dict := "<< /Type /FontDescriptor /FontName /" + cf.ps_name + " /Flags 32 /FontBBox [" + to_text(cf.bbox_x0) + " " + to_text(cf.bbox_y0) + " " + to_text(cf.bbox_x1) + " " + to_text(cf.bbox_y1) + "] /ItalicAngle 0 /Ascent " + to_text(cf.ascent) + " /Descent " + to_text(cf.descent) + " /CapHeight " + to_text(cf.cap_height) + " /StemV 80 /FontFile2 " + to_text(ff_obj) + " 0 R >>"
        pdf_stream_append_obj(fp, offsets, out_pos, fd_dict)

        ttf_len := len(cf.ttf_bytes)
        mut z_ttf_len := 0
        mut z_ttf_buf := null
        if d.compress == 1:
            z_ttf_buf = pdf_zlib_compress_ptr(str_cstr(cf.ttf_bytes), ttf_len, z_ttf_len)
        list_push(offsets, out_pos)
        pdf_stream_write_str(fp, to_text(ff_obj) + " 0 obj\n", out_pos)
        if z_ttf_buf != null:
            pdf_stream_write_str(fp, "<< /Filter /FlateDecode /Length " + to_text(z_ttf_len) + " /Length1 " + to_text(ttf_len) + " >>\nstream\n", out_pos)
            pdf_stream_write_bytes(fp, z_ttf_buf, z_ttf_len, out_pos)
            mem_free(z_ttf_buf)
        else:
            pdf_stream_write_str(fp, "<< /Length " + to_text(ttf_len) + " /Length1 " + to_text(ttf_len) + " >>\nstream\n", out_pos)
            pdf_stream_write_bytes(fp, str_cstr(cf.ttf_bytes), ttf_len, out_pos)
        pdf_stream_write_str(fp, "\nendstream\nendobj\n", out_pos)

        // ToUnicode CMap stream for UTF-8 copy/paste & searchability
        // PDF spec §9.10.3: max 100 entries per beginbfchar..endbfchar block
        usb := strbuf_new(512)
        strbuf_push(usb, "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n")
        n_used := list_size(cf.used_gids)
        mut ui := 0
        while ui < n_used:
            mut chunk := n_used - ui
            if chunk > 100:
                chunk = 100
            strbuf_push_int(usb, chunk)
            strbuf_push(usb, " beginbfchar\n")
            mut ci := 0
            while ci < chunk:
                idx := ui + ci
                strbuf_push(usb, "<" + pdf_hex4(cf.used_gids[(idx)]) + "> <" + pdf_hex4(cf.used_cps[(idx)]) + ">\n")
                ci = ci + 1
            strbuf_push(usb, "endbfchar\n")
            ui = ui + chunk
        strbuf_push(usb, "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n")
        ucmap := strbuf_finish(usb)
        strbuf_free(usb)
        list_push(offsets, out_pos)
        pdf_stream_write_str(fp, to_text(tou_obj) + " 0 obj\n<< /Length " + to_text(len(ucmap)) + " >>\nstream\n", out_pos)
        pdf_stream_write_str(fp, ucmap, out_pos)
        pdf_stream_write_str(fp, "\nendstream\nendobj\n", out_pos)
        fi = fi + 1

    // Image XObjects (/Im1, /Im2, ...) + optional /SMask soft-masks
    mut xobj_res := ""
    mut ii := 0
    while ii < n_imgs:
        im := d.images[(ii)]
        im_obj := img_main_objs[(ii)]
        sm_obj := img_smask_objs[(ii)]
        if ii > 0:
            xobj_res = xobj_res + " "
        xobj_res = xobj_res + "/Im" + to_text(ii + 1) + " " + to_text(im_obj) + " 0 R"
        cs := if im.components == 1: "/DeviceGray" else: "/DeviceRGB"
        dlen := len(im.data)

        mut filt := ""
        mut z_im_len := 0
        mut z_im_buf := null
        if im.is_jpeg == 1:
            filt = " /Filter /DCTDecode"
        elif im.is_flate == 1:
            filt = " /Filter /FlateDecode"
            if im.flate_params != "":
                filt = filt + " " + im.flate_params
        elif d.compress == 1:
            z_im_buf = pdf_zlib_compress_ptr(str_cstr(im.data), dlen, z_im_len)
            if z_im_buf != null:
                filt = " /Filter /FlateDecode"

        smask_ref := if sm_obj > 0: " /SMask " + to_text(sm_obj) + " 0 R" else: ""
        list_push(offsets, out_pos)
        pdf_stream_write_str(fp, to_text(im_obj) + " 0 obj\n", out_pos)
        if z_im_buf != null:
            pdf_stream_write_str(fp, "<< /Type /XObject /Subtype /Image /Width " + to_text(im.width) + " /Height " + to_text(im.height) + " /ColorSpace " + cs + " /BitsPerComponent 8" + filt + smask_ref + " /Length " + to_text(z_im_len) + " >>\nstream\n", out_pos)
            pdf_stream_write_bytes(fp, z_im_buf, z_im_len, out_pos)
            mem_free(z_im_buf)
        else:
            pdf_stream_write_str(fp, "<< /Type /XObject /Subtype /Image /Width " + to_text(im.width) + " /Height " + to_text(im.height) + " /ColorSpace " + cs + " /BitsPerComponent 8" + filt + smask_ref + " /Length " + to_text(dlen) + " >>\nstream\n", out_pos)
            pdf_stream_write_bytes(fp, str_cstr(im.data), dlen, out_pos)
        pdf_stream_write_str(fp, "\nendstream\nendobj\n", out_pos)

        if sm_obj > 0:
            alen := len(im.alpha_data)
            mut z_a_len := 0
            mut z_a_buf := null
            if d.compress == 1:
                z_a_buf = pdf_zlib_compress_ptr(str_cstr(im.alpha_data), alen, z_a_len)
            list_push(offsets, out_pos)
            pdf_stream_write_str(fp, to_text(sm_obj) + " 0 obj\n", out_pos)
            if z_a_buf != null:
                pdf_stream_write_str(fp, "<< /Type /XObject /Subtype /Image /Width " + to_text(im.width) + " /Height " + to_text(im.height) + " /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode /Length " + to_text(z_a_len) + " >>\nstream\n", out_pos)
                pdf_stream_write_bytes(fp, z_a_buf, z_a_len, out_pos)
                mem_free(z_a_buf)
            else:
                pdf_stream_write_str(fp, "<< /Type /XObject /Subtype /Image /Width " + to_text(im.width) + " /Height " + to_text(im.height) + " /ColorSpace /DeviceGray /BitsPerComponent 8 /Length " + to_text(alen) + " >>\nstream\n", out_pos)
                pdf_stream_write_bytes(fp, str_cstr(im.alpha_data), alen, out_pos)
            pdf_stream_write_str(fp, "\nendstream\nendobj\n", out_pos)
        ii = ii + 1

    // Pages + Content Streams
    mut res_str := "<< /Font << " + font_res + " >>"
    if xobj_res != "":
        res_str = res_str + " /XObject << " + xobj_res + " >>"
    res_str = res_str + " >>"

    p = 0
    while p < total_pages:
        content_obj := page_base + p * 2 + 1
        mut annots_str := ""
        if n_links > 0:
            mut li := 0
            while li < n_links:
                lnk := d.links[(li)]
                if lnk.page_idx == p:
                    if annots_str != "":
                        annots_str = annots_str + " "
                    annots_str = annots_str + to_text(link_base + li) + " 0 R"
                li = li + 1
        mut page_dict := "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 " + to_text(d.width) + " " + to_text(d.height) + "] /Resources " + res_str
        if annots_str != "":
            page_dict = page_dict + " /Annots [" + annots_str + "]"
        page_dict = page_dict + " /Contents " + to_text(content_obj) + " 0 R >>"
        pdf_stream_append_obj(fp, offsets, out_pos, page_dict)

        stream_sb := d.pages[(p)]
        mut z_st_len := 0
        mut z_st_buf := null
        if d.compress == 1:
            z_st_buf = pdf_zlib_compress_ptr(stream_sb.buf, stream_sb.len, z_st_len)
        list_push(offsets, out_pos)
        pdf_stream_write_str(fp, to_text(content_obj) + " 0 obj\n", out_pos)
        if z_st_buf != null:
            pdf_stream_write_str(fp, "<< /Filter /FlateDecode /Length " + to_text(z_st_len) + " >>\nstream\n", out_pos)
            pdf_stream_write_bytes(fp, z_st_buf, z_st_len, out_pos)
            mem_free(z_st_buf)
        else:
            pdf_stream_write_str(fp, "<< /Length " + to_text(stream_sb.len) + " >>\nstream\n", out_pos)
            pdf_stream_write_bytes(fp, stream_sb.buf, stream_sb.len, out_pos)
        pdf_stream_write_str(fp, "\nendstream\nendobj\n", out_pos)
        p = p + 1

    // Link Annotation Objects (supports external URI and internal #page:<idx>:<y>)
    mut li := 0
    while li < n_links:
        lnk := d.links[(li)]
        mut annot := ""
        if pdf_starts_with_page_tag(lnk.url) == 1:
            rest := substring(lnk.url, 6, len(lnk.url) - 6)
            mut colon := -1
            mut rk := 0
            while rk < len(rest):
                if byte_at(rest, rk) == 58:
                    colon = rk
                    break
                rk = rk + 1
            mut target_p := 0
            mut target_y := 750
            if colon >= 0:
                target_p = pdf_parse_uint(substring(rest, 0, colon), 0)
                target_y = pdf_parse_uint(substring(rest, colon + 1, len(rest) - colon - 1), 750)
            else:
                target_p = pdf_parse_uint(rest, 0)
            if target_p < 0: target_p = 0
            if target_p >= total_pages: target_p = total_pages - 1
            tp_obj := page_base + target_p * 2
            annot = "<< /Type /Annot /Subtype /Link /Rect [" + to_text(lnk.x) + " " + to_text(lnk.y) + " " + to_text(lnk.x + lnk.w) + " " + to_text(lnk.y + lnk.h) + "] /Border [0 0 0] /Dest [" + to_text(tp_obj) + " 0 R /XYZ 0 " + to_text(target_y) + " 0] >>"
        else:
            annot = "<< /Type /Annot /Subtype /Link /Rect [" + to_text(lnk.x) + " " + to_text(lnk.y) + " " + to_text(lnk.x + lnk.w) + " " + to_text(lnk.y + lnk.h) + "] /Border [0 0 0] /A << /S /URI /URI (" + pdf_escape_literal(lnk.url) + ") >> >>"
        pdf_stream_append_obj(fp, offsets, out_pos, annot)
        li = li + 1

    // Hierarchical Outline (Bookmark) Objects
    if n_outlines > 0:
        ol_parent := vector[int]()
        ol_prev := vector[int]()
        ol_next := vector[int]()
        ol_first := vector[int]()
        ol_last := vector[int]()
        ol_cnt := vector[int]()
        mut oi_idx := 0
        while oi_idx < n_outlines:
            list_push(ol_parent, -1)
            list_push(ol_prev, -1)
            list_push(ol_next, -1)
            list_push(ol_first, -1)
            list_push(ol_last, -1)
            list_push(ol_cnt, 0)
            oi_idx = oi_idx + 1

        mut top_first := -1
        mut top_last := -1
        mut top_cnt := 0
        oi_idx = 0
        while oi_idx < n_outlines:
            lvl := d.outlines[(oi_idx)].level
            mut p_idx := -1
            mut back := oi_idx - 1
            while back >= 0:
                if d.outlines[(back)].level < lvl:
                    p_idx = back
                    break
                back = back - 1
            ol_parent[(oi_idx)] = p_idx
            if p_idx < 0:
                top_cnt = top_cnt + 1
                if top_first < 0:
                    top_first = oi_idx
                if top_last >= 0:
                    ol_next[(top_last)] = oi_idx
                    ol_prev[(oi_idx)] = top_last
                top_last = oi_idx
            else:
                ol_cnt[(p_idx)] = ol_cnt[(p_idx)] + 1
                if ol_first[(p_idx)] < 0:
                    ol_first[(p_idx)] = oi_idx
                prev_child := ol_last[(p_idx)]
                if prev_child >= 0:
                    ol_next[(prev_child)] = oi_idx
                    ol_prev[(oi_idx)] = prev_child
                ol_last[(p_idx)] = oi_idx
            oi_idx = oi_idx + 1

        oroot := "<< /Type /Outlines /First " + to_text(outline_base + 1 + top_first) + " 0 R /Last " + to_text(outline_base + 1 + top_last) + " 0 R /Count " + to_text(top_cnt) + " >>"
        pdf_stream_append_obj(fp, offsets, out_pos, oroot)
        oi_idx = 0
        while oi_idx < n_outlines:
            ol := d.outlines[(oi_idx)]
            p_obj := page_base + ol.page_idx * 2
            p_ref := if ol_parent[(oi_idx)] >= 0: outline_base + 1 + ol_parent[(oi_idx)] else: outline_base
            mut od := "<< /Title (" + pdf_escape_literal(ol.title) + ") /Parent " + to_text(p_ref) + " 0 R"
            if ol_prev[(oi_idx)] >= 0:
                od = od + " /Prev " + to_text(outline_base + 1 + ol_prev[(oi_idx)]) + " 0 R"
            if ol_next[(oi_idx)] >= 0:
                od = od + " /Next " + to_text(outline_base + 1 + ol_next[(oi_idx)]) + " 0 R"
            if ol_first[(oi_idx)] >= 0:
                od = od + " /First " + to_text(outline_base + 1 + ol_first[(oi_idx)]) + " 0 R /Last " + to_text(outline_base + 1 + ol_last[(oi_idx)]) + " 0 R /Count " + to_text(ol_cnt[(oi_idx)])
            od = od + " /Dest [" + to_text(p_obj) + " 0 R /XYZ 0 " + to_text(ol.y) + " 0] >>"
            pdf_stream_append_obj(fp, offsets, out_pos, od)
            oi_idx = oi_idx + 1

    xref_off := out_pos
    total_objs := list_size(offsets) + 1
    pdf_stream_write_str(fp, "xref\n0 " + to_text(total_objs) + "\n", out_pos)
    pdf_stream_write_str(fp, "0000000000 65535 f \n", out_pos)
    mut oi := 0
    while oi < list_size(offsets):
        pdf_stream_write_str(fp, pdf_pad10(offsets[(oi)]) + " 00000 n \n", out_pos)
        oi = oi + 1

    pdf_stream_write_str(fp, "trailer\n<< /Size " + to_text(total_objs) + " /Root 1 0 R /Info 7 0 R >>\n", out_pos)
    pdf_stream_write_str(fp, "startxref\n" + to_text(xref_off) + "\n%%EOF\n", out_pos)

    fclose(fp)

    p = 0
    while p < total_pages:
        strbuf_free(d.pages[(p)])
        p = p + 1

    return out_pos
