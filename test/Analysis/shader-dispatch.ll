; RUN: split-file %s %t
; RUN: dxil-as %t/main.ll -o %t/misleading.spv
; RUN: dxil-analyze %t/misleading.spv -o %t/expected.json
; RUN: %python %S/../../tools/shader-analyze.py %t/misleading.spv | cmp %t/expected.json -
; RUN: %python %S/../../tools/shader-analyze.py %t/misleading.spv -o %t/actual.json
; RUN: cmp %t/expected.json %t/actual.json
; RUN: %python %S/../../tools/shader-analyze.py -o - < %t/misleading.spv | cmp %t/expected.json -
; RUN: %python %S/../../tools/shader-analyze.py - < %t/misleading.spv | cmp %t/expected.json -
; RUN: dxil-as %t/wrapped.ll -o %t/wrapped.bc
; RUN: dxil-analyze %t/wrapped.bc -o %t/wrapped.json
; RUN: %python %S/../../tools/shader-analyze.py %t/wrapped.bc | cmp %t/wrapped.json -
; RUN: %python %S/../../tools/shader-analyze.py < %t/wrapped.bc | cmp %t/wrapped.json -
; RUN: dxil-as --filetype=dxcontainer %S/../Assembler/compute-container.ll -o %t/container.spv
; RUN: dxil-analyze %t/container.spv -o %t/container.json
; RUN: %python %S/../../tools/shader-analyze.py %t/container.spv | cmp %t/container.json -
; RUN: %python %S/../../tools/shader-analyze.py < %t/container.spv | cmp %t/container.json -
; RUN: echo "existing output" > %t/output.json
; RUN: not %python %S/../../tools/shader-analyze.py %t/unknown.ll -o %t/output.json 2>&1 | FileCheck %s --check-prefix=UNKNOWN
; RUN: not %python %S/../../tools/shader-analyze.py %t/short.ll -o %t/output.json 2>&1 | FileCheck %s --check-prefix=UNKNOWN
; RUN: not %python %S/../../tools/shader-analyze.py < %t/unknown.ll 2>&1 | FileCheck %s --check-prefix=UNKNOWN
; RUN: not %python %S/../../tools/shader-analyze.py %t/missing.spv 2>&1 | FileCheck %s --check-prefix=MISSING
; RUN: %python -c "from pathlib import Path; Path(r'%t/broken.bc').write_bytes(b'BC\xc0\xde')"
; RUN: not %python %S/../../tools/shader-analyze.py %t/broken.bc -o %t/output.json 2>&1 | FileCheck %s --check-prefix=BACKEND
; RUN: FileCheck %s --check-prefix=UNCHANGED --input-file=%t/output.json
; RUN: mkdir -p %t/empty-path
; RUN: not env PATH=%t/empty-path %python %S/../../tools/shader-analyze.py %t/misleading.spv 2>&1 | FileCheck %s --check-prefix=MISSING-TOOL

; UNKNOWN: shader-analyze.py: error: {{.*}}unrecognized shader format
; MISSING: shader-analyze.py: error: {{.*}}missing.spv
; BACKEND: error:
; UNCHANGED: {{^existing output$}}
; MISSING-TOOL: shader-analyze.py: error: {{.*}}dxil-analyze

;--- main.ll
define i32 @main(i32 %value) {
  %sum = add i32 %value, 1
  ret i32 %sum
}

;--- wrapped.ll
target triple = "x86_64-apple-darwin"
define i32 @wrapped() { ret i32 42 }

;--- unknown.ll
not a shader
;--- short.ll
BC
