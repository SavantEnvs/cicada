#![no_main]
use libfuzzer_sys::{fuzz_target, Corpus};
use cicada_fuzz::{parsers::heredoc, shell::Shell};

// Heredoc detection/body extraction on multi-line text. A fresh Shell per input keeps results
// independent of earlier inputs (heredoc bodies are parked in the Shell).
fuzz_target!(|data: &[u8]| -> Corpus {
    let Ok(s) = std::str::from_utf8(data) else {
        return Corpus::Reject;
    };
    let mut sh = Shell::new();
    let _ = heredoc::split_buffer(s);
    if let Ok((line, markers)) = heredoc::preprocess(s, &mut sh) {
        let out = heredoc::apply_to_bodies(&mut sh, &line, |b| b.to_string());
        std::hint::black_box(out);
        heredoc::forget(&mut sh, &markers);
    }
    heredoc::forget_transients_in_line(&mut sh, s);
    Corpus::Keep
});
