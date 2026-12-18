// Pure Cluster TrueType (.ttf) font parser for PDF /TrueType embedding.

import src.img_embed
import src.pdf_writer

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
    return f
