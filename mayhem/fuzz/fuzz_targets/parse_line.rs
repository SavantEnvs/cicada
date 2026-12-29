#![no_main]
use libfuzzer_sys::{fuzz_target, Corpus};

// Same function as the public cicada::parse_line (lib.rs just forwards to it) (shell command-line tokenizer).
fuzz_target!(|data: &[u8]| -> Corpus {
    let Ok(s) = std::str::from_utf8(data) else {
        return Corpus::Reject; // parse_line takes &str
    };
    let _ = cicada_fuzz::parsers::parser_line::parse_line(s);
    Corpus::Keep
});
