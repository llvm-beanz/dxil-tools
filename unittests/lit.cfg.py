import os

import lit.formats

config.name = "DXIL tools unit tests"
config.suffixes = []
config.test_source_root = config.test_exec_root
config.test_format = lit.formats.GoogleTest(
    config.llvm_build_mode, "Tests", run_under=config.gtest_run_under
)

for var in [
    "TMP", "TEMP", "HOME", "SystemDrive",
    "ASAN_SYMBOLIZER_PATH", "HWASAN_SYMBOLIZER_PATH", "MSAN_SYMBOLIZER_PATH",
    "TSAN_SYMBOLIZER_PATH", "UBSAN_SYMBOLIZER_PATH",
    "ASAN_OPTIONS", "HWASAN_OPTIONS", "MSAN_OPTIONS", "RTSAN_OPTIONS",
    "TSAN_OPTIONS", "UBSAN_OPTIONS",
]:
    if var in os.environ:
        config.environment[var] = os.environ[var]
