; RUN: split-file %s %t
; RUN: not dxil-analyze %t/missing.bc 2>&1 | FileCheck %s --check-prefix=MISSING
; RUN: echo "existing output" > %t/output.json
; RUN: not dxil-analyze %t/invalid.ll -o %t/output.json 2>&1 | FileCheck %s --check-prefix=INVALID
; RUN: FileCheck %s --check-prefix=UNCHANGED --input-file=%t/output.json
; RUN: dxil-as %t/valid.ll -o %t.bc
; RUN: not dxil-analyze %t.bc -o %t/missing/output.json 2>&1 | FileCheck %s --check-prefix=OUTPUT
; RUN: not dxil-analyze %t/container.ll 2>&1 | FileCheck %s --check-prefix=CONTAINER
; RUN: dxil-as %t/dynamic.ll -o %t.dynamic.bc
; RUN: not dxil-analyze %t.dynamic.bc -o %t/output.json 2>&1 | FileCheck %s --check-prefix=OPCODE
; RUN: dxil-as %t/missing-opcode.ll -o %t.missing-opcode.bc
; RUN: not dxil-analyze %t.missing-opcode.bc 2>&1 | FileCheck %s --check-prefix=OPCODE
; RUN: dxil-as %t/wide-opcode.ll -o %t.wide-opcode.bc
; RUN: not dxil-analyze %t.wide-opcode.bc 2>&1 | FileCheck %s --check-prefix=OPCODE
; RUN: FileCheck %s --check-prefix=UNCHANGED --input-file=%t/output.json

; MISSING: dxil-analyze{{.*}}: {{.*}}missing.bc:
; INVALID: error: Invalid bitcode signature
; UNCHANGED: {{^existing output$}}
; OUTPUT: dxil-analyze{{.*}}: {{.*}}missing/output.json:
; CONTAINER: dxil-analyze{{.*}}: {{.*}}container.ll:
; OPCODE: DXIL call to 'dx.op.{{.*}}' in function 'main' must have a constant i32 opcode

;--- invalid.ll
not bitcode
;--- valid.ll
define void @main() { ret void }
;--- container.ll
DXBC
;--- dynamic.ll
declare void @dx.op.barrier(i32, i32)
define void @main(i32 %opcode) {
  call void @dx.op.barrier(i32 %opcode, i32 0)
  ret void
}
;--- missing-opcode.ll
declare void @dx.op.invalid()
define void @main() {
  call void @dx.op.invalid()
  ret void
}
;--- wide-opcode.ll
declare void @dx.op.invalid(i128)
define void @main() {
  call void @dx.op.invalid(i128 18446744073709551616)
  ret void
}
