/// Bounded wildcard matching: '*' stays within a directory, '**' spans directories.
pub fn matches(pattern: []const u8, value: []const u8) bool {
    var p: usize = 0;
    var v: usize = 0;
    var star: ?usize = null;
    var retry: usize = 0;
    var recursive = false;

    while (v < value.len) {
        if (p < pattern.len and pattern[p] == '*') {
            recursive = p + 1 < pattern.len and pattern[p + 1] == '*';
            p += if (recursive) @as(usize, 2) else 1;
            star = p;
            retry = v;
        } else if (p < pattern.len and (pattern[p] == value[v] or (pattern[p] == '?' and value[v] != '/'))) {
            p += 1;
            v += 1;
        } else if (star) |after| {
            if (retry >= value.len or (!recursive and value[retry] == '/')) return false;
            retry += 1;
            v = retry;
            p = after;
        } else return false;
    }

    while (p < pattern.len and pattern[p] == '*') p += 1;

    return p == pattern.len;
}
