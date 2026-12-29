#![no_main]
use libfuzzer_sys::{fuzz_target, Corpus};

// The shell's arithmetic path: execute.rs only calls run_calculator when tools::is_arithmetic(line)
// holds (core.rs try_run_calculator), so inputs failing that check are rejected, as a real caller would.
fuzz_target!(|data: &[u8]| -> Corpus {
    let Ok(s) = std::str::from_utf8(data) else {
        return Corpus::Reject;
    };
    if !cicada_fuzz::tools::is_arithmetic(s) {
        return Corpus::Reject;
    }
    let _ = cicada_fuzz::core::run_calculator(s);
    Corpus::Keep
});
