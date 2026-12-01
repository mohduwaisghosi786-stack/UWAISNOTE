//! Ultra-fast UTF-16 text engine for UWAISNOTE.
//!
//! Operates directly on UTF-16 code units so offsets match JavaScript's
//! HTMLTextAreaElement (`selectionStart` / `selectionEnd`) 1-to-1, even with
//! Devanagari, Unicode, or emoji text.

use std::alloc::{alloc, dealloc, Layout};
use std::slice;

const LF: u16 = 0x000A;
const CR: u16 = 0x000D;

/// Allocate a buffer of `len` UTF-16 code units in WASM linear memory.
#[no_mangle]
pub extern "C" fn uwais_alloc_u16(len: usize) -> *mut u16 {
    if len == 0 {
        return std::ptr::NonNull::<u16>::dangling().as_ptr();
    }
    let Ok(layout) = Layout::array::<u16>(len) else {
        return std::ptr::null_mut();
    };
    // SAFETY: Layout is non-zero sized and properly aligned for u16.
    unsafe { alloc(layout) as *mut u16 }
}

/// Free a previously allocated UTF-16 buffer.
#[no_mangle]
pub unsafe extern "C" fn uwais_free_u16(ptr: *mut u16, len: usize) {
    if ptr.is_null() || len == 0 {
        return;
    }
    if let Ok(layout) = Layout::array::<u16>(len) {
        dealloc(ptr as *mut u8, layout);
    }
}

/// Count total logical lines (1 + number of `\n`).
#[no_mangle]
pub unsafe extern "C" fn uwais_count_lines(ptr: *const u16, len: usize) -> usize {
    if ptr.is_null() || len == 0 {
        return 1;
    }
    let text = slice::from_raw_parts(ptr, len);
    count_lines_slice(text)
}

pub fn count_lines_slice(text: &[u16]) -> usize {
    let mut lines = 1usize;
    for &ch in text {
        if ch == LF {
            lines += 1;
        }
    }
    lines
}

/// Return packed `(start << 32) | end` UTF-16 offsets covering 0-based lines
/// `line_a..=line_b` (inclusive), excluding trailing `\r`/`\n` of the last line.
#[no_mangle]
pub unsafe extern "C" fn uwais_line_range(
    ptr: *const u16,
    len: usize,
    line_a: usize,
    line_b: usize,
) -> u64 {
    if ptr.is_null() || len == 0 {
        return 0;
    }
    let text = slice::from_raw_parts(ptr, len);
    let (start, end) = line_range_slice(text, line_a, line_b);
    ((start as u64) << 32) | (end as u64)
}

pub fn line_range_slice(text: &[u16], line_a: usize, line_b: usize) -> (usize, usize) {
    let (target_start, target_end) = if line_a <= line_b {
        (line_a, line_b)
    } else {
        (line_b, line_a)
    };

    let mut cur_line = 0usize;
    let mut range_start = text.len();
    let mut line_start = 0usize;

    for (i, &ch) in text.iter().enumerate() {
        if ch == LF {
            if cur_line == target_start {
                range_start = line_start;
            }
            if cur_line == target_end {
                let range_end = if i > line_start && text[i - 1] == CR {
                    i - 1
                } else {
                    i
                };
                return (range_start.min(range_end), range_end);
            }
            cur_line += 1;
            line_start = i + 1;
        }
    }

    // Reached end of text without hitting a newline after target_end.
    if cur_line <= target_start {
        // Clamp to last line if target_start exceeds total lines.
        let start = if cur_line == target_start {
            line_start
        } else {
            line_start
        };
        return (start, text.len());
    }

    if cur_line > target_start && range_start == text.len() {
        range_start = 0;
    }
    (range_start.min(text.len()), text.len())
}

/// Return packed `(line_1based << 32) | col_1based` for a UTF-16 cursor offset.
#[no_mangle]
pub unsafe extern "C" fn uwais_cursor_line_col(
    ptr: *const u16,
    len: usize,
    pos: usize,
) -> u64 {
    if ptr.is_null() || len == 0 {
        return (1u64 << 32) | 1u64;
    }
    let text = slice::from_raw_parts(ptr, len);
    let (line, col) = cursor_line_col_slice(text, pos);
    ((line as u64) << 32) | (col as u64)
}

pub fn cursor_line_col_slice(text: &[u16], pos: usize) -> (usize, usize) {
    let clamped = pos.min(text.len());
    let mut line = 1usize;
    let mut last_lf_next = 0usize;
    for (i, &ch) in text[..clamped].iter().enumerate() {
        if ch == LF {
            line += 1;
            last_lf_next = i + 1;
        }
    }
    (line, clamped - last_lf_next + 1)
}

#[inline]
fn eq_u16(a: u16, b: u16, case_sensitive: bool) -> bool {
    if case_sensitive || a == b {
        return a == b;
    }
    let la = if (b'A' as u16..=b'Z' as u16).contains(&a) {
        a + 32
    } else {
        a
    };
    let lb = if (b'A' as u16..=b'Z' as u16).contains(&b) {
        b + 32
    } else {
        b
    };
    la == lb
}

/// Find next occurrence of `query` starting at `from` (wrapping around to 0).
/// Returns `-1` if not found, or packed `(start << 32) | end`.
#[no_mangle]
pub unsafe extern "C" fn uwais_find_next(
    ptr: *const u16,
    len: usize,
    q_ptr: *const u16,
    q_len: usize,
    from: usize,
    case_sensitive: u32,
) -> i64 {
    if ptr.is_null() || q_ptr.is_null() || len == 0 || q_len == 0 || q_len > len {
        return -1;
    }
    let text = slice::from_raw_parts(ptr, len);
    let query = slice::from_raw_parts(q_ptr, q_len);
    match find_next_slice(text, query, from, case_sensitive != 0) {
        Some((s, e)) => (((s as u64) << 32) | (e as u64)) as i64,
        None => -1,
    }
}

pub fn find_next_slice(
    text: &[u16],
    query: &[u16],
    from: usize,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    if query.is_empty() || query.len() > text.len() {
        return None;
    }
    let max_start = text.len() - query.len();
    let start_pos = from.min(text.len());

    let matches_at = |idx: usize| -> bool {
        query
            .iter()
            .enumerate()
            .all(|(j, &q)| eq_u16(text[idx + j], q, case_sensitive))
    };

    for i in start_pos..=max_start {
        if matches_at(i) {
            return Some((i, i + query.len()));
        }
    }
    for i in 0..start_pos.min(max_start + 1) {
        if matches_at(i) {
            return Some((i, i + query.len()));
        }
    }
    None
}

/// Find previous occurrence of `query` ending at or before `before` (wrapping around).
#[no_mangle]
pub unsafe extern "C" fn uwais_find_prev(
    ptr: *const u16,
    len: usize,
    q_ptr: *const u16,
    q_len: usize,
    before: usize,
    case_sensitive: u32,
) -> i64 {
    if ptr.is_null() || q_ptr.is_null() || len == 0 || q_len == 0 || q_len > len {
        return -1;
    }
    let text = slice::from_raw_parts(ptr, len);
    let query = slice::from_raw_parts(q_ptr, q_len);
    match find_prev_slice(text, query, before, case_sensitive != 0) {
        Some((s, e)) => (((s as u64) << 32) | (e as u64)) as i64,
        None => -1,
    }
}

pub fn find_prev_slice(
    text: &[u16],
    query: &[u16],
    before: usize,
    case_sensitive: bool,
) -> Option<(usize, usize)> {
    if query.is_empty() || query.len() > text.len() {
        return None;
    }
    let max_start = text.len() - query.len();
    let limit = before.min(max_start);

    let matches_at = |idx: usize| -> bool {
        query
            .iter()
            .enumerate()
            .all(|(j, &q)| eq_u16(text[idx + j], q, case_sensitive))
    };

    for i in (0..=limit).rev() {
        if matches_at(i) {
            return Some((i, i + query.len()));
        }
    }
    for i in (limit + 1..=max_start).rev() {
        if matches_at(i) {
            return Some((i, i + query.len()));
        }
    }
    None
}

/// Transform ASCII/UTF-16 buffer in-place:
/// `mode = 0`: UPPERCASE
/// `mode = 1`: lowercase
/// `mode = 2`: Title Case
/// `mode = 3`: Trim leading/trailing spaces on each line (returns new length)
#[no_mangle]
pub unsafe extern "C" fn uwais_transform_u16(ptr: *mut u16, len: usize, mode: u32) -> usize {
    if ptr.is_null() || len == 0 {
        return 0;
    }
    let buf = slice::from_raw_parts_mut(ptr, len);
    transform_u16_slice(buf, mode)
}

pub fn transform_u16_slice(buf: &mut [u16], mode: u32) -> usize {
    match mode {
        0 => {
            for ch in buf.iter_mut() {
                if (b'a' as u16..=b'z' as u16).contains(ch) {
                    *ch -= 32;
                }
            }
            buf.len()
        }
        1 => {
            for ch in buf.iter_mut() {
                if (b'A' as u16..=b'Z' as u16).contains(ch) {
                    *ch += 32;
                }
            }
            buf.len()
        }
        2 => {
            let mut new_word = true;
            for ch in buf.iter_mut() {
                let c = *ch;
                if c == 0x20 || c == 0x09 || c == LF || c == CR {
                    new_word = true;
                } else if new_word {
                    if (b'a' as u16..=b'z' as u16).contains(&c) {
                        *ch = c - 32;
                    }
                    new_word = false;
                } else if (b'A' as u16..=b'Z' as u16).contains(&c) {
                    *ch = c + 32;
                }
            }
            buf.len()
        }
        3 => {
            let mut write = 0usize;
            let mut i = 0usize;
            while i <= buf.len() {
                let mut end = i;
                while end < buf.len() && buf[end] != LF {
                    end += 1;
                }
                let mut s = i;
                let mut e = end;
                while s < e && (buf[s] == 0x20 || buf[s] == 0x09) {
                    s += 1;
                }
                while e > s && (buf[e - 1] == 0x20 || buf[e - 1] == 0x09 || buf[e - 1] == CR) {
                    e -= 1;
                }
                for idx in s..e {
                    buf[write] = buf[idx];
                    write += 1;
                }
                if end < buf.len() && buf[end] == LF {
                    buf[write] = LF;
                    write += 1;
                    i = end + 1;
                } else {
                    break;
                }
            }
            write
        }
        _ => buf.len(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn to_u16(s: &str) -> Vec<u16> {
        s.encode_utf16().collect()
    }

    fn from_u16(s: &[u16]) -> String {
        String::from_utf16_lossy(s)
    }

    #[test]
    fn test_line_count_and_ranges() {
        let text = to_u16("ABCDE1234F\nMOHD UWAIS\n\n01/01/1999");
        assert_eq!(count_lines_slice(&text), 4);
        assert_eq!(line_range_slice(&text, 0, 0), (0, 10));
        assert_eq!(line_range_slice(&text, 1, 1), (11, 21));
        assert_eq!(line_range_slice(&text, 2, 2), (22, 22));
        assert_eq!(line_range_slice(&text, 3, 3), (23, 33));
        // Dragging backwards from line 2 to line 0
        assert_eq!(line_range_slice(&text, 2, 0), (0, 22));
        assert_eq!(line_range_slice(&text, 0, 1), (0, 21));
    }

    #[test]
    fn test_unicode_utf16_offsets() {
        let text = to_u16("पैन कार्ड\nABCDE1234F");
        let (s, e) = line_range_slice(&text, 1, 1);
        assert_eq!(from_u16(&text[s..e]), "ABCDE1234F");
    }

    #[test]
    fn test_cursor_line_col() {
        let text = to_u16("alpha\nbeta\ngamma");
        assert_eq!(cursor_line_col_slice(&text, 0), (1, 1));
        assert_eq!(cursor_line_col_slice(&text, 6), (2, 1));
        assert_eq!(cursor_line_col_slice(&text, 8), (2, 3));
        assert_eq!(cursor_line_col_slice(&text, 16), (3, 6));
    }

    #[test]
    fn test_find_next_and_prev() {
        let text = to_u16("Pan: abcde\nName: Rahul\nPan: XYZ");
        let q = to_u16("pan");
        assert_eq!(find_next_slice(&text, &q, 0, false), Some((0, 3)));
        assert_eq!(find_next_slice(&text, &q, 1, false), Some((23, 26)));
        assert_eq!(find_next_slice(&text, &q, 24, false), Some((0, 3)));
        assert_eq!(find_prev_slice(&text, &q, 22, false), Some((0, 3)));
        assert_eq!(find_next_slice(&text, &q, 0, true), None);
    }

    #[test]
    fn test_transforms() {
        let mut buf = to_u16("  mohd uwais  \n  abcde1234f ");
        let new_len = transform_u16_slice(&mut buf, 3);
        assert_eq!(from_u16(&buf[..new_len]), "mohd uwais\nabcde1234f");

        let mut buf2 = to_u16("mohd uwais");
        transform_u16_slice(&mut buf2, 2);
        assert_eq!(from_u16(&buf2), "Mohd Uwais");
        transform_u16_slice(&mut buf2, 0);
        assert_eq!(from_u16(&buf2), "MOHD UWAIS");
        transform_u16_slice(&mut buf2, 1);
        assert_eq!(from_u16(&buf2), "mohd uwais");
    }
}
