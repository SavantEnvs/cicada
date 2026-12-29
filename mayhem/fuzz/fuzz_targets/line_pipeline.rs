#![no_main]
use libfuzzer_sys::{fuzz_target, Corpus};
use cicada_fuzz::parsers::parser_line;

// Pipeline splitting, redirection extraction and token re-assembly, as the executor drives them.
fuzz_target!(|data: &[u8]| -> Corpus {
    let Ok(s) = std::str::from_utf8(data) else {
        return Corpus::Reject;
    };
    let info = parser_line::parse_line(s);
    let _ = parser_line::tokens_to_redirections(&info.tokens);
    let _ = parser_line::tokens_to_line(&info.tokens);
    let _ = parser_line::tokens_to_args(&info.tokens);
    let _ = parser_line::line_to_plain_tokens(s);
    let _ = parser_line::line_to_cmds(s);
    let _ = parser_line::strip_marks(s);
    Corpus::Keep
});
