; RUN: split-file %s %t
; RUN: dxil-as %t/counts.ll -o %t.bc
; RUN: dxil-analyze %t.bc > %t.json
; RUN: FileCheck %s --input-file=%t.json --match-full-lines
; RUN: %python -c "import json; d = json.load(open(r'%t.json')); assert d['instruction_count'] == sum(f['instruction_count'] for f in d['functions'])"
; RUN: dxil-analyze %t.bc -o %t.output.json
; RUN: cmp %t.json %t.output.json
; RUN: dxil-analyze %t.bc -o - | cmp %t.json -
; RUN: dxil-analyze < %t.bc | cmp %t.json -
; RUN: dxil-as %t/empty.ll -o %t.empty.bc
; RUN: dxil-analyze %t.empty.bc | FileCheck %s --check-prefix=EMPTY
; RUN: dxil-as %S/../Assembler/compute-container.ll -o %t.shader.bc
; RUN: dxil-as --filetype=dxcontainer %S/../Assembler/compute-container.ll -o %t.dxil
; RUN: dxil-analyze %t.shader.bc > %t.shader.json
; RUN: dxil-analyze %t.dxil | cmp %t.shader.json -
; RUN: dxil-analyze < %t.dxil | cmp %t.shader.json -

; CHECK:      {
; CHECK-NEXT:   "alu_count": 2,
; CHECK-NEXT:   "basic_block_count": 4,
; CHECK-NEXT:   "coordination_count": 0,
; CHECK-NEXT:   "functions": [
; CHECK-NEXT:     {
; CHECK-NEXT:       "alu_count": 1,
; CHECK-NEXT:       "basic_block_count": 3,
; CHECK-NEXT:       "coordination_count": 0,
; CHECK-NEXT:       "instruction_count": 7,
; CHECK-NEXT:       "memory_count": 0,
; CHECK-NEXT:       "memory_read_count": 0,
; CHECK-NEXT:       "memory_write_count": 0,
; CHECK-NEXT:       "name": "main",
; CHECK-NEXT:       "special_math_count": 0,
; CHECK-NEXT:       "texture_sampling_count": 0
; CHECK-NEXT:     },
; CHECK-NEXT:     {
; CHECK-NEXT:       "alu_count": 1,
; CHECK-NEXT:       "basic_block_count": 1,
; CHECK-NEXT:       "coordination_count": 0,
; CHECK-NEXT:       "instruction_count": 2,
; CHECK-NEXT:       "memory_count": 0,
; CHECK-NEXT:       "memory_read_count": 0,
; CHECK-NEXT:       "memory_write_count": 0,
; CHECK-NEXT:       "name": "helper\"\\name",
; CHECK-NEXT:       "special_math_count": 0,
; CHECK-NEXT:       "texture_sampling_count": 0
; CHECK-NEXT:     }
; CHECK-NEXT:   ],
; CHECK-NEXT:   "instruction_count": 9,
; CHECK-NEXT:   "memory_count": 0,
; CHECK-NEXT:   "memory_read_count": 0,
; CHECK-NEXT:   "memory_write_count": 0,
; CHECK-NEXT:   "special_math_count": 0,
; CHECK-NEXT:   "texture_sampling_count": 0
; CHECK-NEXT: }

; EMPTY:      {
; EMPTY-NEXT:   "alu_count": 0,
; EMPTY-NEXT:   "basic_block_count": 0,
; EMPTY-NEXT:   "coordination_count": 0,
; EMPTY-NEXT:   "functions": [],
; EMPTY-NEXT:   "instruction_count": 0,
; EMPTY-NEXT:   "memory_count": 0,
; EMPTY-NEXT:   "memory_read_count": 0,
; EMPTY-NEXT:   "memory_write_count": 0,
; EMPTY-NEXT:   "special_math_count": 0,
; EMPTY-NEXT:   "texture_sampling_count": 0
; EMPTY-NEXT: }

;--- counts.ll
declare void @external()
declare void @llvm.dbg.declare(metadata, metadata, metadata)
declare void @llvm.dbg.value(metadata, i64, metadata, metadata)

define i32 @main(i1 %condition, i32 %value) {
entry:
  %slot = alloca i32
  call void @llvm.dbg.declare(metadata i32* %slot, metadata !5, metadata !DIExpression()), !dbg !3
  call void @llvm.dbg.value(metadata i32 %value, i64 0, metadata !5, metadata !DIExpression()), !dbg !3
  %sum = add i32 %value, 1, !dbg !3
  br i1 %condition, label %then, label %exit
then:
  call void @external()
  br label %exit
exit:
  %result = phi i32 [ %sum, %entry ], [ %value, %then ]
  ret i32 %result
}

define internal i32 @"helper\22\5Cname"(i32 %value) {
  %product = mul i32 %value, 2
  ret i32 %product
}

!llvm.module.flags = !{!0}
!llvm.dbg.cu = !{!1}
!0 = !{i32 2, !"Debug Info Version", i32 3}
!1 = !DICompileUnit(language: DW_LANG_C99, file: !4, subprograms: !{!2})
!2 = !DISubprogram(name: "main", file: !4, type: !6, function: i32 (i1, i32)* @main)
!3 = !DILocation(line: 1, scope: !2)
!4 = !DIFile(filename: "shader.hlsl", directory: "/")
!5 = !DILocalVariable(tag: DW_TAG_auto_variable, scope: !2, name: "value", file: !4, line: 1, type: !7)
!6 = !DISubroutineType(types: !{})
!7 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)

;--- empty.ll
declare void @external()
