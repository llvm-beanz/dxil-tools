; RUN: split-file %s %t
; RUN: not dxil-analyze %t/missing.bc 2>&1 | FileCheck %s --check-prefix=MISSING
; RUN: echo "existing output" > %t/output.json
; RUN: not dxil-analyze %t/invalid.ll -o %t/output.json 2>&1 | FileCheck %s --check-prefix=INVALID
; RUN: FileCheck %s --check-prefix=UNCHANGED --input-file=%t/output.json
; RUN: dxil-as %t/valid.ll -o %t.bc
; RUN: not dxil-analyze %t.bc -o %t/missing/output.json 2>&1 | FileCheck %s --check-prefix=OUTPUT
; RUN: not dxil-analyze %t/container.ll 2>&1 | FileCheck %s --check-prefix=CONTAINER

; MISSING: dxil-analyze{{.*}}: {{.*}}missing.bc:
; INVALID: error: Invalid bitcode signature
; UNCHANGED: {{^existing output$}}
; OUTPUT: dxil-analyze{{.*}}: {{.*}}missing/output.json:
; CONTAINER: dxil-analyze{{.*}}: {{.*}}container.ll:

;--- invalid.ll
not bitcode
;--- valid.ll
define void @main() { ret void }
;--- container.ll
DXBC
