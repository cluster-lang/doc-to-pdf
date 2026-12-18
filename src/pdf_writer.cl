// Pure Cluster PDF 1.4 writer engine (Type1 + TrueType TTF fonts, JPEG/RGB Image XObjects, xref).

import std.strbuf

extern fn fopen(path: ptr, mode: ptr) -> ptr
extern fn fwrite(buf: ptr, sz: int, cnt: int, fp: ptr) -> int
extern fn fclose(fp: ptr) -> int

model PdfImage:
    width: int := 0
    height: int := 0
    components: int := 3
    is_jpeg: int := 0
    data: string := ""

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

model PdfDoc:
    width: int := 595
    height: int := 842
    title: string := ""
    author: string := ""
    pages: vector[StrBuf]
    images: vector[PdfImage]
    custom_fonts: vector[PdfTtfFont]
    cur_page: int := -1

fn pdf_new(w: int, h: int, title: string, author: string) -> PdfDoc:
    d := PdfDoc()
    d.width = w
    d.height = h
    d.title = title
    d.author = author
    d.pages = vector[StrBuf]()
    d.images = vector[PdfImage]()
    d.custom_fonts = vector[PdfTtfFont]()
    d.cur_page = -1
    return d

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
    pdf_emit(d, pdf_fmt_unit_255(r) + " " + pdf_fmt_unit_255(g) + " " + pdf_fmt_unit_255(b) + " rg\n")

fn pdf_set_stroke_rgb(&d: PdfDoc, r: int, g: int, b: int):
    pdf_emit(d, pdf_fmt_unit_255(r) + " " + pdf_fmt_unit_255(g) + " " + pdf_fmt_unit_255(b) + " RG\n")

fn pdf_set_fill_rgb_on(&d: PdfDoc, page_idx: int, r: int, g: int, b: int):
    pdf_emit_on(d, page_idx, pdf_fmt_unit_255(r) + " " + pdf_fmt_unit_255(g) + " " + pdf_fmt_unit_255(b) + " rg\n")

fn pdf_set_stroke_rgb_on(&d: PdfDoc, page_idx: int, r: int, g: int, b: int):
    pdf_emit_on(d, page_idx, pdf_fmt_unit_255(r) + " " + pdf_fmt_unit_255(g) + " " + pdf_fmt_unit_255(b) + " RG\n")

fn pdf_fill_rect(&d: PdfDoc, x: int, y: int, w: int, h: int):
    pdf_emit(d, to_text(x) + " " + to_text(y) + " " + to_text(w) + " " + to_text(h) + " re f\n")

fn pdf_stroke_rect(&d: PdfDoc, x: int, y: int, w: int, h: int, lw_x10: int):
    lw_str := to_text(lw_x10 / 10) + "." + to_text(lw_x10 % 10)
    pdf_emit(d, lw_str + " w " + to_text(x) + " " + to_text(y) + " " + to_text(w) + " " + to_text(h) + " re S\n")

fn pdf_draw_line(&d: PdfDoc, x1: int, y1: int, x2: int, y2: int, lw_x10: int):
    lw_str := to_text(lw_x10 / 10) + "." + to_text(lw_x10 % 10)
    pdf_emit(d, lw_str + " w " + to_text(x1) + " " + to_text(y1) + " m " + to_text(x2) + " " + to_text(y2) + " l S\n")

fn pdf_draw_line_on(&d: PdfDoc, page_idx: int, x1: int, y1: int, x2: int, y2: int, lw_x10: int):
    lw_str := to_text(lw_x10 / 10) + "." + to_text(lw_x10 % 10)
    pdf_emit_on(d, page_idx, lw_str + " w " + to_text(x1) + " " + to_text(y1) + " m " + to_text(x2) + " " + to_text(y2) + " l S\n")

fn pdf_draw_image(&d: PdfDoc, img_idx: int, x: int, y: int, w: int, h: int):
    pdf_emit(d, "q " + to_text(w) + " 0 0 " + to_text(h) + " " + to_text(x) + " " + to_text(y) + " cm /Im" + to_text(img_idx) + " Do Q\n")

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

fn pdf_draw_text(&d: PdfDoc, font_id: int, size: int, x: int, y: int, text: string):
    if text == "":
        return
    esc := pdf_escape_literal(text)
    pdf_emit(d, "BT /F" + to_text(font_id) + " " + to_text(size) + " Tf " + to_text(x) + " " + to_text(y) + " Td (" + esc + ") Tj ET\n")

fn pdf_draw_text_on(&d: PdfDoc, page_idx: int, font_id: int, size: int, x: int, y: int, text: string):
    if text == "":
        return
    esc := pdf_escape_literal(text)
    pdf_emit_on(d, page_idx, "BT /F" + to_text(font_id) + " " + to_text(size) + " Tf " + to_text(x) + " " + to_text(y) + " Td (" + esc + ") Tj ET\n")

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

fn pdf_measure_doc_text_pt_x10(d: PdfDoc, font_id: int, size: int, text: string) -> int:
    if font_id <= 4:
        return pdf_measure_text_pt_x10(font_id, size, text)
    cf_idx := font_id - 5
    if cf_idx < 0 or cf_idx >= list_size(d.custom_fonts):
        return pdf_measure_text_pt_x10(1, size, text)
    cf := d.custom_fonts[(cf_idx)]
    clean := pdf_sanitize_text(text)
    n := len(clean)
    mut em_sum := 0
    mut i := 0
    while i < n:
        c := byte_at(clean, i)
        mut w := 550
        if c >= 32 and c <= 255:
            idx := c - 32
            if idx < list_size(cf.widths):
                w = cf.widths[(idx)]
        em_sum = em_sum + w
        i = i + 1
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

fn pdf_write(&d: PdfDoc, path: string) -> int:
    n_pages := list_size(d.pages)
    if n_pages == 0:
        pdf_add_page(d)
    total_pages := list_size(d.pages)
    n_imgs := list_size(d.images)
    n_cfonts := list_size(d.custom_fonts)

    out := strbuf_new(32768)
    offsets := vector[int]()

    strbuf_push(out, "%PDF-1.4\n")

    // Precompute object IDs:
    // 1 = Catalog, 2 = Pages, 3..6 = F1..F4, 7 = Info
    // Custom fonts: 3 objs each starting at 8
    // Images: 1 obj each starting at 8 + n_cfonts * 3
    // Pages: 2 objs each starting at 8 + n_cfonts * 3 + n_imgs
    cfont_base := 8
    img_base := cfont_base + n_cfonts * 3
    page_base := img_base + n_imgs

    // Obj 1: Catalog
    pdf_append_obj(out, offsets, "<< /Type /Catalog /Pages 2 0 R >>")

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
    pdf_append_obj(out, offsets, "<< /Type /Pages /Kids " + kids + " /Count " + to_text(total_pages) + " >>")

    // Obj 3..6: Standard Type1 Fonts
    pdf_append_obj(out, offsets, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
    pdf_append_obj(out, offsets, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>")
    pdf_append_obj(out, offsets, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Oblique /Encoding /WinAnsiEncoding >>")
    pdf_append_obj(out, offsets, "<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>")

    // Obj 7: Info
    mut info_str := "<< /Producer (cluster-pdf 1.0 - Pure Cluster)"
    if d.title != "":
        info_str = info_str + " /Title (" + pdf_escape_literal(d.title) + ")"
    if d.author != "":
        info_str = info_str + " /Author (" + pdf_escape_literal(d.author) + ")"
    info_str = info_str + " >>"
    pdf_append_obj(out, offsets, info_str)

    // Custom TrueType Fonts (/F5, /F6, ...)
    mut font_res := "/F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R"
    mut fi := 0
    while fi < n_cfonts:
        cf := d.custom_fonts[(fi)]
        f_obj := cfont_base + fi * 3
        fd_obj := f_obj + 1
        ff_obj := f_obj + 2
        slot_id := 5 + fi
        font_res = font_res + " /F" + to_text(slot_id) + " " + to_text(f_obj) + " 0 R"

        wsb := strbuf_new(1024)
        strbuf_push(wsb, "[")
        mut wi := 0
        while wi < list_size(cf.widths):
            if wi > 0:
                strbuf_push_char(wsb, 32)
            strbuf_push_int(wsb, cf.widths[(wi)])
            wi = wi + 1
        strbuf_push(wsb, "]")
        widths_str := strbuf_finish(wsb)
        strbuf_free(wsb)

        f_dict := "<< /Type /Font /Subtype /TrueType /BaseFont /" + cf.ps_name + " /FirstChar 32 /LastChar 255 /Widths " + widths_str + " /FontDescriptor " + to_text(fd_obj) + " 0 R /Encoding /WinAnsiEncoding >>"
        pdf_append_obj(out, offsets, f_dict)

        fd_dict := "<< /Type /FontDescriptor /FontName /" + cf.ps_name + " /Flags 32 /FontBBox [" + to_text(cf.bbox_x0) + " " + to_text(cf.bbox_y0) + " " + to_text(cf.bbox_x1) + " " + to_text(cf.bbox_y1) + "] /ItalicAngle 0 /Ascent " + to_text(cf.ascent) + " /Descent " + to_text(cf.descent) + " /CapHeight " + to_text(cf.cap_height) + " /StemV 80 /FontFile2 " + to_text(ff_obj) + " 0 R >>"
        pdf_append_obj(out, offsets, fd_dict)

        ttf_len := len(cf.ttf_bytes)
        list_push(offsets, out.len)
        strbuf_push(out, to_text(ff_obj) + " 0 obj\n")
        strbuf_push(out, "<< /Length " + to_text(ttf_len) + " /Length1 " + to_text(ttf_len) + " >>\nstream\n")
        strbuf_push_bytes(out, str_cstr(cf.ttf_bytes), ttf_len)
        strbuf_push(out, "\nendstream\nendobj\n")
        fi = fi + 1

    // Image XObjects (/Im1, /Im2, ...)
    mut xobj_res := ""
    mut ii := 0
    while ii < n_imgs:
        im := d.images[(ii)]
        im_obj := img_base + ii
        if ii > 0:
            xobj_res = xobj_res + " "
        xobj_res = xobj_res + "/Im" + to_text(ii + 1) + " " + to_text(im_obj) + " 0 R"
        cs := if im.components == 1: "/DeviceGray" else: "/DeviceRGB"
        filt := if im.is_jpeg == 1: " /Filter /DCTDecode" else: ""
        dlen := len(im.data)
        list_push(offsets, out.len)
        strbuf_push(out, to_text(im_obj) + " 0 obj\n")
        strbuf_push(out, "<< /Type /XObject /Subtype /Image /Width " + to_text(im.width) + " /Height " + to_text(im.height) + " /ColorSpace " + cs + " /BitsPerComponent 8" + filt + " /Length " + to_text(dlen) + " >>\nstream\n")
        strbuf_push_bytes(out, str_cstr(im.data), dlen)
        strbuf_push(out, "\nendstream\nendobj\n")
        ii = ii + 1

    // Pages + Content Streams
    mut res_str := "<< /Font << " + font_res + " >>"
    if xobj_res != "":
        res_str = res_str + " /XObject << " + xobj_res + " >>"
    res_str = res_str + " >>"

    p = 0
    while p < total_pages:
        content_obj := page_base + p * 2 + 1
        page_dict := "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 " + to_text(d.width) + " " + to_text(d.height) + "] /Resources " + res_str + " /Contents " + to_text(content_obj) + " 0 R >>"
        pdf_append_obj(out, offsets, page_dict)

        stream_sb := d.pages[(p)]
        list_push(offsets, out.len)
        strbuf_push(out, to_text(content_obj) + " 0 obj\n")
        strbuf_push(out, "<< /Length " + to_text(stream_sb.len) + " >>\nstream\n")
        strbuf_push_bytes(out, stream_sb.buf, stream_sb.len)
        strbuf_push(out, "\nendstream\nendobj\n")
        p = p + 1

    xref_off := out.len
    total_objs := list_size(offsets) + 1
    strbuf_push(out, "xref\n0 " + to_text(total_objs) + "\n")
    strbuf_push(out, "0000000000 65535 f \n")
    mut oi := 0
    while oi < list_size(offsets):
        strbuf_push(out, pdf_pad10(offsets[(oi)]) + " 00000 n \n")
        oi = oi + 1

    strbuf_push(out, "trailer\n<< /Size " + to_text(total_objs) + " /Root 1 0 R /Info 7 0 R >>\n")
    strbuf_push(out, "startxref\n" + to_text(xref_off) + "\n%%EOF\n")

    total_bytes := out.len
    wrc := pdf_write_binary_file(path, out.buf, out.len)

    p = 0
    while p < total_pages:
        strbuf_free(d.pages[(p)])
        p = p + 1
    strbuf_free(out)

    if wrc < 0:
        return -1
    return total_bytes
