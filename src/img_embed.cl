// Pure Cluster JPEG & PNG image loader for PDF XObject embedding.

import std.strbuf
import std.compress
import src.paths
import src.pdf_writer

extern fn fopen(path: ptr, mode: ptr) -> ptr
extern fn fread(buf: ptr, sz: int, cnt: int, fp: ptr) -> int
extern fn fclose(fp: ptr) -> int

fn img_read_binary(path: string) -> string:
    fp := fopen(str_cstr(path), str_cstr("rb"))
    if fp == null:
        return ""
    mut cap := 65536
    mut buf := mem_alloc(cap)
    mut total := 0
    while 1 == 1:
        if total + 16384 > cap:
            ncap := cap * 2
            nbuf := mem_realloc(buf, ncap)
            if nbuf == null:
                break
            buf = nbuf
            cap = ncap
        got := fread(ptr_add(buf, total), 1, 16384, fp)
        if got <= 0:
            break
        total = total + got
    fclose(fp)
    if total <= 0:
        mem_free(buf)
        return ""
    out := str_from_parts(buf, total)
    mem_free(buf)
    return out

fn img_u16be(s: string, o: int) -> int:
    if o < 0 or o + 1 >= len(s):
        return 0
    return byte_at(s, o) * 256 + byte_at(s, o + 1)

fn img_u32be(s: string, o: int) -> int:
    if o < 0 or o + 3 >= len(s):
        return 0
    return byte_at(s, o) * 16777216 + byte_at(s, o + 1) * 65536 + byte_at(s, o + 2) * 256 + byte_at(s, o + 3)

fn img_load_jpeg(raw: string) -> PdfImage:
    n := len(raw)
    if n < 4 or byte_at(raw, 0) != 255 or byte_at(raw, 1) != 216:
        return PdfImage()
    mut i := 2
    while i + 3 < n:
        if byte_at(raw, i) != 255:
            i = i + 1
            continue
        while i < n and byte_at(raw, i) == 255:
            i = i + 1
        if i >= n:
            break
        m := byte_at(raw, i)
        i = i + 1
        if m == 0 or (m >= 208 and m <= 215) or m == 1 or m == 216:
            continue
        if m == 217 or m == 218:
            break
        seg_len := img_u16be(raw, i)
        if seg_len < 2 or i + seg_len > n:
            break
        if m == 192 or m == 193 or m == 194:
            h := img_u16be(raw, i + 3)
            w := img_u16be(raw, i + 5)
            comp := byte_at(raw, i + 7)
            if w > 0 and h > 0 and (comp == 1 or comp == 3):
                return PdfImage(width=w, height=h, components=comp, is_jpeg=1, data=raw)
            return PdfImage()
        i = i + seg_len
    return PdfImage()

fn png_paeth(a: int, b: int, c: int) -> int:
    p := a + b - c
    pa := if p >= a: p - a else: a - p
    pb := if p >= b: p - b else: b - p
    pc := if p >= c: p - c else: c - p
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c

fn img_load_png(raw: string) -> PdfImage:
    n := len(raw)
    if n < 33:
        return PdfImage()
    if byte_at(raw, 0) != 137 or byte_at(raw, 1) != 80 or byte_at(raw, 2) != 78 or byte_at(raw, 3) != 71:
        return PdfImage()

    mut w := 0
    mut h := 0
    mut bit_depth := 0
    mut color_type := 0
    mut interlace := 0
    mut plte := ""
    mut trns := ""
    idat_sb := strbuf_new(8192)

    mut pos := 8
    while pos + 12 <= n:
        clen := img_u32be(raw, pos)
        ctype := substring(raw, pos + 4, 4)
        dstart := pos + 8
        if dstart + clen + 4 > n:
            break
        if ctype == "IHDR" and clen >= 13:
            w = img_u32be(raw, dstart)
            h = img_u32be(raw, dstart + 4)
            bit_depth = byte_at(raw, dstart + 8)
            color_type = byte_at(raw, dstart + 9)
            interlace = byte_at(raw, dstart + 12)
        elif ctype == "PLTE" and clen >= 3:
            plte = substring(raw, dstart, clen)
        elif ctype == "tRNS" and clen >= 1:
            trns = substring(raw, dstart, clen)
        elif ctype == "IDAT":
            strbuf_push_bytes(idat_sb, ptr_add(str_cstr(raw), dstart), clen)
        elif ctype == "IEND":
            break
        pos = dstart + clen + 4

    zdata := strbuf_finish(idat_sb)
    strbuf_free(idat_sb)

    if w <= 0 or h <= 0 or bit_depth != 8 or interlace != 0:
        return PdfImage()
    mut bpp := 0
    if color_type == 0: bpp = 1
    elif color_type == 2: bpp = 3
    elif color_type == 3:
        if len(plte) < 3:
            return PdfImage()
        bpp = 1
    elif color_type == 4: bpp = 2
    elif color_type == 6: bpp = 4
    else:
        return PdfImage()

    // Fast path: non-alpha 8-bit PNG (color_type 0 or 2) passes raw IDAT zlib stream directly
    // into PDF with FlateDecode + PNG Predictor 15 — zero pixel decode or recompression!
    if (color_type == 0 or color_type == 2) and len(zdata) > 0:
        parms := "/DecodeParms << /Predictor 15 /Colors " + to_text(bpp) + " /BitsPerComponent 8 /Columns " + to_text(w) + " >>"
        return PdfImage(width=w, height=h, components=bpp, is_jpeg=0, is_flate=1, flate_params=parms, data=zdata)

    stride := w * bpp
    expected_bytes := h * (stride + 1)
    inf_buf := mem_alloc(expected_bytes + 64)
    got_inf := zlib_decompress_ptr(str_cstr(zdata), len(zdata), inf_buf, expected_bytes + 64)
    if got_inf < expected_bytes:
        mem_free(inf_buf)
        return PdfImage()

    prev_row := mem_alloc(stride)
    cur_row := mem_alloc(stride)
    mut k := 0
    while k < stride:
        ptr_write_u8(ptr_add(prev_row, k), 0)
        k = k + 1

    rgb_sb := strbuf_new(w * h * 3)
    alpha_sb := strbuf_new(w * h)
    mut has_alpha := 0
    plte_n := len(plte) / 3
    trns_n := len(trns)
    mut y := 0
    while y < h:
        row_off := y * (stride + 1)
        ftype := ptr_read_u8(ptr_add(inf_buf, row_off))
        mut x := 0
        while x < stride:
            raw_b := ptr_read_u8(ptr_add(inf_buf, row_off + 1 + x))
            a := if x >= bpp: ptr_read_u8(ptr_add(cur_row, x - bpp)) else: 0
            b := ptr_read_u8(ptr_add(prev_row, x))
            c := if x >= bpp: ptr_read_u8(ptr_add(prev_row, x - bpp)) else: 0
            mut val := raw_b
            if ftype == 1: val = (raw_b + a) & 255
            elif ftype == 2: val = (raw_b + b) & 255
            elif ftype == 3: val = (raw_b + (a + b) / 2) & 255
            elif ftype == 4: val = (raw_b + png_paeth(a, b, c)) & 255
            ptr_write_u8(ptr_add(cur_row, x), val)
            x = x + 1

        mut px := 0
        while px < w:
            off := px * bpp
            if color_type == 3:
                pidx := ptr_read_u8(ptr_add(cur_row, off))
                if pidx < plte_n:
                    strbuf_push_char(rgb_sb, byte_at(plte, pidx * 3))
                    strbuf_push_char(rgb_sb, byte_at(plte, pidx * 3 + 1))
                    strbuf_push_char(rgb_sb, byte_at(plte, pidx * 3 + 2))
                else:
                    strbuf_push_char(rgb_sb, 0)
                    strbuf_push_char(rgb_sb, 0)
                    strbuf_push_char(rgb_sb, 0)
                al := if pidx < trns_n: byte_at(trns, pidx) else: 255
                if al < 255:
                    has_alpha = 1
                strbuf_push_char(alpha_sb, al)
            elif bpp == 1:
                g := ptr_read_u8(ptr_add(cur_row, off))
                strbuf_push_char(rgb_sb, g)
                strbuf_push_char(rgb_sb, g)
                strbuf_push_char(rgb_sb, g)
            elif bpp == 2:
                g := ptr_read_u8(ptr_add(cur_row, off))
                al := ptr_read_u8(ptr_add(cur_row, off + 1))
                strbuf_push_char(rgb_sb, g)
                strbuf_push_char(rgb_sb, g)
                strbuf_push_char(rgb_sb, g)
                if al < 255:
                    has_alpha = 1
                strbuf_push_char(alpha_sb, al)
            elif bpp == 3:
                strbuf_push_char(rgb_sb, ptr_read_u8(ptr_add(cur_row, off)))
                strbuf_push_char(rgb_sb, ptr_read_u8(ptr_add(cur_row, off + 1)))
                strbuf_push_char(rgb_sb, ptr_read_u8(ptr_add(cur_row, off + 2)))
            else:
                r := ptr_read_u8(ptr_add(cur_row, off))
                g := ptr_read_u8(ptr_add(cur_row, off + 1))
                bl := ptr_read_u8(ptr_add(cur_row, off + 2))
                al := ptr_read_u8(ptr_add(cur_row, off + 3))
                strbuf_push_char(rgb_sb, r)
                strbuf_push_char(rgb_sb, g)
                strbuf_push_char(rgb_sb, bl)
                if al < 255:
                    has_alpha = 1
                strbuf_push_char(alpha_sb, al)
            px = px + 1

        k = 0
        while k < stride:
            ptr_write_u8(ptr_add(prev_row, k), ptr_read_u8(ptr_add(cur_row, k)))
            k = k + 1
        y = y + 1

    mem_free(inf_buf)
    mem_free(prev_row)
    mem_free(cur_row)
    rgb_bytes := strbuf_finish(rgb_sb)
    strbuf_free(rgb_sb)
    mut alpha_bytes := ""
    if has_alpha == 1:
        alpha_bytes = strbuf_finish(alpha_sb)
    strbuf_free(alpha_sb)
    return PdfImage(width=w, height=h, components=3, is_jpeg=0, data=rgb_bytes, alpha_data=alpha_bytes)

fn img_load_for_pdf(path: string, base_dir: string) -> PdfImage:
    mut full := path
    if byte_at(path, 0) != 47 and base_dir != "" and base_dir != ".":
        full = p_join(base_dir, path)
    raw := img_read_binary(full)
    if raw == "" and full != path:
        raw2 := img_read_binary(path)
        if raw2 == "":
            return PdfImage()
        if len(raw2) >= 2 and byte_at(raw2, 0) == 255 and byte_at(raw2, 1) == 216:
            return img_load_jpeg(raw2)
        return img_load_png(raw2)
    if raw == "":
        return PdfImage()
    if len(raw) >= 2 and byte_at(raw, 0) == 255 and byte_at(raw, 1) == 216:
        return img_load_jpeg(raw)
    return img_load_png(raw)
