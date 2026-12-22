// Pure Cluster TrueType (.ttf) font parser for PDF /TrueType embedding.

import src.img_embed
import src.pdf_writer

fn ttf_utf8_next(s: string, &pos: int) -> int:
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

fn ttf_s16be(s: string, o: int) -> int:
    u := img_u16be(s, o)
    if u >= 32768:
        return u - 65536
    return u

fn ttf_find_table(raw: string, tag4: string, &out_off: int, &out_len: int) -> int:
    if len(raw) < 12:
        return 0
    num_tables := img_u16be(raw, 4)
    mut i := 0
    while i < num_tables:
        rec := 12 + i * 16
        if rec + 16 > len(raw):
            break
        t := substring(raw, rec, 4)
        if t == tag4:
            out_off = img_u32be(raw, rec + 8)
            out_len = img_u32be(raw, rec + 12)
            return 1
        i = i + 1
    return 0

fn ttf_cmap_lookup(raw: string, cmap_off: int, cp: int) -> int:
    if cmap_off <= 0 or cmap_off + 4 > len(raw):
        return 0
    num_sub := img_u16be(raw, cmap_off + 2)
    mut fmt4_off := 0
    mut i := 0
    while i < num_sub:
        rec := cmap_off + 4 + i * 8
        if rec + 8 > len(raw):
            break
        pid := img_u16be(raw, rec)
        eid := img_u16be(raw, rec + 2)
        sub_off := cmap_off + img_u32be(raw, rec + 4)
        if sub_off + 2 <= len(raw) and img_u16be(raw, sub_off) == 4:
            if (pid == 3 and eid == 1) or pid == 0 or fmt4_off == 0:
                fmt4_off = sub_off
        i = i + 1

    if fmt4_off == 0 or fmt4_off + 14 > len(raw):
        return 0
    seg_count := img_u16be(raw, fmt4_off + 6) / 2
    end_off := fmt4_off + 14
    start_off := end_off + seg_count * 2 + 2
    delta_off := start_off + seg_count * 2
    range_off := delta_off + seg_count * 2

    mut s := 0
    while s < seg_count:
        ec := img_u16be(raw, end_off + s * 2)
        if cp <= ec:
            sc := img_u16be(raw, start_off + s * 2)
            if cp >= sc:
                delta := ttf_s16be(raw, delta_off + s * 2)
                ro := img_u16be(raw, range_off + s * 2)
                if ro == 0:
                    return (cp + delta) & 65535
                g_addr := range_off + s * 2 + ro + (cp - sc) * 2
                gid := img_u16be(raw, g_addr)
                if gid == 0:
                    return 0
                return (gid + delta) & 65535
            return 0
        s = s + 1
    return 0

fn ttf_load_font(path: string, fallback_name: string) -> PdfTtfFont:
    raw := img_read_binary(path)
    if len(raw) < 64:
        return PdfTtfFont()

    mut head_off := 0; mut head_len := 0
    mut hhea_off := 0; mut hhea_len := 0
    mut hmtx_off := 0; mut hmtx_len := 0
    mut cmap_off := 0; mut cmap_len := 0

    if ttf_find_table(raw, "head", head_off, head_len) == 0 or head_len < 54:
        return PdfTtfFont()
    if ttf_find_table(raw, "hhea", hhea_off, hhea_len) == 0 or hhea_len < 36:
        return PdfTtfFont()
    if ttf_find_table(raw, "hmtx", hmtx_off, hmtx_len) == 0:
        return PdfTtfFont()
    has_cmap := ttf_find_table(raw, "cmap", cmap_off, cmap_len)
    if has_cmap == 0:
        cmap_off = 0

    mut upm := img_u16be(raw, head_off + 18)
    if upm <= 0:
        upm = 1000
    x0 := (ttf_s16be(raw, head_off + 36) * 1000) / upm
    y0 := (ttf_s16be(raw, head_off + 38) * 1000) / upm
    x1 := (ttf_s16be(raw, head_off + 40) * 1000) / upm
    y1 := (ttf_s16be(raw, head_off + 42) * 1000) / upm

    asc := (ttf_s16be(raw, hhea_off + 4) * 1000) / upm
    desc := (ttf_s16be(raw, hhea_off + 6) * 1000) / upm
    num_hmetrics := img_u16be(raw, hhea_off + 34)

    widths := vector[int]()
    mut ch := 32
    while ch <= 255:
        gid := if cmap_off > 0: ttf_cmap_lookup(raw, cmap_off, ch) else: 0
        mut m_idx := gid
        if m_idx >= num_hmetrics and num_hmetrics > 0:
            m_idx = num_hmetrics - 1
        mut adv := 550
        if num_hmetrics > 0 and hmtx_off + m_idx * 4 + 2 <= len(raw):
            adv = (img_u16be(raw, hmtx_off + m_idx * 4) * 1000) / upm
        list_push(widths, adv)
        ch = ch + 1

    // Clean PostScript name (ASCII alphanumeric / '-' only)
    mut ps := ""
    mut k := 0
    while k < len(fallback_name):
        c := byte_at(fallback_name, k)
        if (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 45:
            ps = ps + chr(c)
        k = k + 1
    if ps == "":
        ps = "CustomTTF"

    f := PdfTtfFont()
    f.ps_name = ps
    f.ascent = asc
    f.descent = desc
    f.cap_height = (asc * 85) / 100
    f.bbox_x0 = x0
    f.bbox_y0 = y0
    f.bbox_x1 = x1
    f.bbox_y1 = y1
    f.widths = widths
    f.ttf_bytes = raw
    f.cmap_off = cmap_off
    f.hmtx_off = hmtx_off
    f.num_hmetrics = num_hmetrics
    f.upm = upm
    f.used_cps = vector[int]()
    f.used_gids = vector[int]()
    f.used_widths = vector[int]()
    return f

fn ttf_lookup_gid_and_width(&f: PdfTtfFont, cp: int, &out_w: int) -> int:
    mut i := 0
    while i < list_size(f.used_cps):
        if f.used_cps[(i)] == cp:
            out_w = f.used_widths[(i)]
            return f.used_gids[(i)]
        i = i + 1
    gid := if f.cmap_off > 0: ttf_cmap_lookup(f.ttf_bytes, f.cmap_off, cp) else: 0
    mut m_idx := gid
    if m_idx >= f.num_hmetrics and f.num_hmetrics > 0:
        m_idx = f.num_hmetrics - 1
    mut adv := 550
    if f.num_hmetrics > 0 and f.hmtx_off + m_idx * 4 + 2 <= len(f.ttf_bytes):
        adv = (img_u16be(f.ttf_bytes, f.hmtx_off + m_idx * 4) * 1000) / f.upm
    list_push(f.used_cps, cp)
    list_push(f.used_gids, gid)
    list_push(f.used_widths, adv)
    out_w = adv
    return gid

fn ttf_encode_hex_utf8(&f: PdfTtfFont, text: string) -> string:
    hex_chars := "0123456789ABCDEF"
    n := len(text)
    sb := strbuf_new(n * 4 + 4)
    mut pos := 0
    while pos < n:
        cp := ttf_utf8_next(text, pos)
        mut w := 550
        gid := ttf_lookup_gid_and_width(f, cp, w)
        strbuf_push_char(sb, byte_at(hex_chars, (gid >> 12) & 15))
        strbuf_push_char(sb, byte_at(hex_chars, (gid >> 8) & 15))
        strbuf_push_char(sb, byte_at(hex_chars, (gid >> 4) & 15))
        strbuf_push_char(sb, byte_at(hex_chars, gid & 15))
    out := strbuf_finish(sb)
    strbuf_free(sb)
    return out

fn ttf_measure_utf8_pt_x10(&f: PdfTtfFont, size: int, text: string) -> int:
    n := len(text)
    mut pos := 0
    mut em_sum := 0
    while pos < n:
        cp := ttf_utf8_next(text, pos)
        mut w := 550
        ttf_lookup_gid_and_width(f, cp, w)
        em_sum = em_sum + w
    return (em_sum * size) / 100
