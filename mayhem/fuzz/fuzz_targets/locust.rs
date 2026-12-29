#![no_main]
use libfuzzer_sys::{fuzz_target, Corpus};
use cicada_fuzz::parsers::locust::parse_lines;

// Script grammar (if/for/while/functions) — parse only, then walk the whole tree.
fuzz_target!(|data: &[u8]| -> Corpus {
    let Ok(s) = std::str::from_utf8(data) else {
        return Corpus::Reject;
    };
    if let Ok(pairs) = parse_lines(s) {
        let mut n = 0usize;
        for pair in pairs.flatten() {
            n += pair.as_str().len();
        }
        std::hint::black_box(n);
    }
    Corpus::Keep
});
