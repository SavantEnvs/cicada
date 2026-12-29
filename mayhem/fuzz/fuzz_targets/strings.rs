#![no_main]
use libfuzzer_sys::{fuzz_target, Corpus};
use cicada_fuzz::{shell, shell::Shell, tools};
use std::collections::HashMap;

// String helpers the shell applies to user text: quote handling, field splitting, prompt-continuation
// trimming, arithmetic/env-assignment detection. Input is split on NUL into (text, sep); the regex
// helpers in libs::re are only ever called with fixed patterns in the code base, so they are reached
// through trim_multiline_prompts rather than with a fuzzed pattern.
fuzz_target!(|data: &[u8]| -> Corpus {
    let Ok(s) = std::str::from_utf8(data) else {
        return Corpus::Reject;
    };
    let mut it = s.splitn(2, '\0');
    let text = it.next().unwrap_or("");
    let sep = it.next().unwrap_or("");

    let _ = tools::unquote(text);
    let _ = tools::wrap_sep_string(sep, text);
    let _ = tools::is_arithmetic(text);
    let _ = tools::is_env(text);
    let sh = Shell::new();
    let _ = tools::split_into_fields(&sh, text, &HashMap::new());
    let _ = shell::trim_multiline_prompts(text);
    Corpus::Keep
});
