// Fleet policy (SPEC 6.2 item 15): turn LeakSanitizer off at build time; ASan/UBSan stay on.
extern "C" int __lsan_is_turned_off() { return 1; }
