// Path and string utility helpers for cluster-pdf.

import std.strings

fn p_to_lower(s: string) -> string:
    n := len(s)
    out := ""
    i := 0
    while i < n:
        c := byte_at(s, i)
        if c >= 65 and c <= 90:
            out = out + chr(c + 32)
        else:
            out = out + substring(s, i, 1)
        i = i + 1
    return out

fn p_last_slash(path: string) -> int:
    n := len(path)
    i := n - 1
    while i >= 0:
        c := byte_at(path, i)
        if c == 47 or c == 92:
            return i
        i = i - 1
    return -1

fn p_basename(path: string) -> string:
    idx := p_last_slash(path)
    if idx < 0:
        return path
    return substring(path, idx + 1, len(path) - idx - 1)

fn p_dirname(path: string) -> string:
    idx := p_last_slash(path)
    if idx < 0:
        return "."
    if idx == 0:
        return "/"
    return substring(path, 0, idx)

fn p_join(dir: string, name: string) -> string:
    if dir == "" or dir == ".":
        return name
    last := byte_at(dir, len(dir) - 1)
    if last == 47 or last == 92:
        return dir + name
    return dir + "/" + name

fn p_lower_ext(path: string) -> string:
    base := p_basename(path)
    n := len(base)
    i := n - 1
    while i >= 0:
        if byte_at(base, i) == 46:
            return p_to_lower(substring(base, i, n - i))
        i = i - 1
    return ""

fn p_replace_ext(path: string, new_ext: string) -> string:
    slash := p_last_slash(path)
    n := len(path)
    i := n - 1
    while i > slash:
        if byte_at(path, i) == 46:
            return substring(path, 0, i) + new_ext
        i = i - 1
    return path + new_ext

fn p_stem(path: string) -> string:
    base := p_basename(path)
    n := len(base)
    i := n - 1
    while i >= 0:
        if byte_at(base, i) == 46:
            return substring(base, 0, i)
        i = i - 1
    return base
