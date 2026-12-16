; RUN: split-file %s %t
; RUN: dxil-as %t/llvm.ll -o %t.llvm.bc
; RUN: dxil-analyze %t.llvm.bc -o %t.llvm.json
; RUN: %python %t/check.py %t.llvm.json %t/llvm.expected.json
; RUN: dxil-as %t/dxil.ll -o %t.dxil.bc
; RUN: dxil-analyze %t.dxil.bc -o %t.dxil.json
; RUN: %python %t/check.py %t.dxil.json %t/dxil.expected.json

;--- check.py
import json
import sys

with open(sys.argv[1]) as f:
    report = json.load(f)
with open(sys.argv[2]) as f:
    expected = json.load(f)

keys = [
    "instruction_count", "basic_block_count", "alu_count", "special_math_count",
    "memory_count", "memory_read_count", "memory_write_count",
    "texture_sampling_count", "coordination_count",
]
functions = report.pop("functions")
assert [f["name"] for f in functions] == list(expected)
total = dict.fromkeys(keys, 0)
for function in functions:
    name = function.pop("name")
    counts = dict.fromkeys(keys, 0)
    counts.update(expected[name])
    assert function == counts, (name, function, counts)
    for key in keys:
        total[key] += counts[key]
assert report == total, (report, total)

;--- llvm.expected.json
{
  "alu": {"instruction_count": 15, "basic_block_count": 1, "alu_count": 14},
  "special_math": {"instruction_count": 12, "basic_block_count": 1, "special_math_count": 11},
  "memory": {"instruction_count": 7, "basic_block_count": 1, "memory_count": 5, "memory_read_count": 3, "memory_write_count": 4},
  "coordination": {"instruction_count": 7, "basic_block_count": 1, "coordination_count": 5},
  "bookkeeping": {"instruction_count": 12, "basic_block_count": 2}
}

;--- llvm.ll
declare i32 @llvm.ctpop.i32(i32)
declare float @llvm.fma.f32(float, float, float)
declare float @llvm.sqrt.f32(float)
declare float @llvm.sin.f32(float)
declare float @llvm.pow.f32(float, float)
declare float @llvm.exp2.f32(float)
declare float @llvm.log2.f32(float)
declare void @llvm.memcpy.p0i8.p0i8.i32(i8*, i8*, i32, i32, i1)
declare void @llvm.memmove.p0i8.p0i8.i32(i8*, i8*, i32, i32, i1)
declare void @llvm.memset.p0i8.i32(i8*, i8, i32, i32, i1)
declare void @external()

define void @alu(i32 %x, float %f, i32* %p, <2 x float> %v) {
  %sum = add i32 %x, 1
  %address = getelementptr i32, i32* %p, i32 %x
  %icmp = icmp eq i32 %x, 0
  %fcmp = fcmp oeq float %f, 0.0
  %selected = select i1 %icmp, i32 %x, i32 0
  %tofloat = sitofp i32 %x to float
  %toint = fptoui float %f to i32
  %extended = zext i32 %x to i64
  %truncated = trunc i32 %x to i16
  %double = fpext float %f to double
  %half = fptrunc float %f to half
  %bits = call i32 @llvm.ctpop.i32(i32 %x)
  %fma = call float @llvm.fma.f32(float %f, float %f, float %f)
  %vector = fadd <2 x float> %v, %v
  ret void
}

define void @special_math(i32 %x, float %f) {
  %sdiv = sdiv i32 %x, 3
  %udiv = udiv i32 %x, 3
  %fdiv = fdiv float %f, 3.0
  %srem = srem i32 %x, 3
  %urem = urem i32 %x, 3
  %frem = frem float %f, 3.0
  %sqrt = call float @llvm.sqrt.f32(float %f)
  %sin = call float @llvm.sin.f32(float %f)
  %pow = call float @llvm.pow.f32(float %f, float %f)
  %exp = call float @llvm.exp2.f32(float %f)
  %log = call float @llvm.log2.f32(float %f)
  ret void
}

define void @memory(i8* %p, i8* %q) {
  %slot = alloca i8
  %value = load i8, i8* %p
  store i8 %value, i8* %q
  call void @llvm.memcpy.p0i8.p0i8.i32(i8* %q, i8* %p, i32 16, i32 1, i1 false)
  call void @llvm.memmove.p0i8.p0i8.i32(i8* %q, i8* %p, i32 16, i32 1, i1 false)
  call void @llvm.memset.p0i8.i32(i8* %q, i8 0, i32 16, i32 1, i1 false)
  ret void
}

define void @coordination(i32 addrspace(3)* %p) {
  %value = load atomic i32, i32 addrspace(3)* %p seq_cst, align 4
  store atomic i32 %value, i32 addrspace(3)* %p seq_cst, align 4
  fence seq_cst
  %old = atomicrmw add i32 addrspace(3)* %p, i32 1 seq_cst
  %pair = cmpxchg i32 addrspace(3)* %p, i32 %old, i32 1 seq_cst seq_cst
  %success = extractvalue { i32, i1 } %pair, 1
  ret void
}

define void @bookkeeping(i32* %p, <2 x i32> %v, void ()* %callee) {
entry:
  %bytes = bitcast i32* %p to i8*
  %integer = ptrtoint i32* %p to i32
  %pointer = inttoptr i32 %integer to i32*
  %shared = addrspacecast i32* %p to i32 addrspace(3)*
  %element = extractelement <2 x i32> %v, i32 0
  %insert = insertelement <2 x i32> %v, i32 %element, i32 1
  %shuffle = shufflevector <2 x i32> %v, <2 x i32> %v, <2 x i32> zeroinitializer
  call void @external()
  call void %callee()
  br label %exit
exit:
  %merged = phi i32 [ %integer, %entry ]
  ret void
}

;--- dxil.expected.json
{
  "alu": {"instruction_count": 8, "basic_block_count": 1, "alu_count": 7},
  "special_math": {"instruction_count": 8, "basic_block_count": 1, "special_math_count": 7},
  "memory": {"instruction_count": 7, "basic_block_count": 1, "memory_count": 6, "memory_read_count": 4, "memory_write_count": 2},
  "sampling": {"instruction_count": 5, "basic_block_count": 1, "texture_sampling_count": 4},
  "coordination": {"instruction_count": 9, "basic_block_count": 1, "coordination_count": 8},
  "bookkeeping": {"instruction_count": 11, "basic_block_count": 1}
}

;--- dxil.ll
%Handle = type { i8* }
%ResRet = type { float, float, float, float, i32 }
%CBufRet = type { float, float, float, float }
%TwoInts = type { i32, i32 }

declare float @dx.op.unary.f32(i32, float)
declare i32 @dx.op.unaryBits.i32(i32, i32)
declare float @dx.op.binary.f32(i32, float, float)
declare %TwoInts @dx.op.binaryWithTwoOuts.i32(i32, i32, i32)
declare float @dx.op.tertiary.f32(i32, float, float, float)
declare float @dx.op.dot2.f32(i32, float, float, float, float)
declare i32 @dx.op.legacyF32ToF16(i32, float)
declare %CBufRet @dx.op.cbufferLoadLegacy.f32(i32, %Handle, i32)
declare %ResRet @dx.op.bufferLoad.f32(i32, %Handle, i32, i32)
declare %ResRet @dx.op.textureLoad.f32(i32, %Handle, i32, i32, i32, i32, i32, i32, i32)
declare %ResRet @dx.op.rawBufferLoad.f32(i32, %Handle, i32, i32, i8, i32)
declare void @dx.op.bufferStore.f32(i32, %Handle, i32, i32, float, float, float, float, i8)
declare void @dx.op.textureStore.f32(i32, %Handle, i32, i32, i32, float, float, float, float, i8)
declare %ResRet @dx.op.sample.f32(i32, %Handle, %Handle, float, float, float, float, i32, i32, i32, float)
declare %ResRet @dx.op.sampleLevel.f32(i32, %Handle, %Handle, float, float, float, float, i32, i32, i32, float)
declare %ResRet @dx.op.textureGather.f32(i32, %Handle, %Handle, float, float, float, float, i32, i32, i32)
declare %ResRet @dx.op.textureGatherRaw.f32(i32, %Handle, %Handle, float, float, float, float, i32, i32, i32)
declare i32 @dx.op.atomicBinOp.i32(i32, %Handle, i32, i32, i32, i32, i32)
declare i32 @dx.op.bufferUpdateCounter(i32, %Handle, i8)
declare void @dx.op.barrier(i32, i32)
declare void @dx.op.barrierByMemoryType(i32, i32, i32)
declare float @dx.op.waveActiveOp.f32(i32, float, i8, i8)
declare float @dx.op.quadReadLaneAt.f32(i32, float, i32)
declare i32 @dx.op.waveMultiPrefixBitCount(i32, i1, i32, i32, i32, i32)
declare %Handle @dx.op.createHandle(i32, i8, i32, i32, i1)
declare %Handle @dx.op.createHandleForLib(i32, %Handle)
declare %Handle @dx.op.annotateHandle(i32, %Handle, { i32, i32 })
declare float @dx.op.bitcastI32toF32(i32, i32)
declare float @dx.op.loadInput.f32(i32, i32, i32, i8, i32)
declare void @dx.op.storeOutput.f32(i32, i32, i32, i8, float)
declare i32 @dx.op.threadId.i32(i32, i32)
declare i32 @dx.op.getDimensions(i32, %Handle, i32)
declare void @dx.op.future(i32)
declare float @not.dx.op.unary.f32(i32, float)

define void @alu(float %f, i32 %i) {
  %abs = call float @dx.op.unary.f32(i32 6, float %f)
  %round = call float @dx.op.unary.f32(i32 26, float %f)
  %bits = call i32 @dx.op.unaryBits.i32(i32 31, i32 %i)
  %min = call float @dx.op.binary.f32(i32 35, float %f, float %f)
  %fma = call float @dx.op.tertiary.f32(i32 47, float %f, float %f, float %f)
  %dot = call float @dx.op.dot2.f32(i32 54, float %f, float %f, float %f, float %f)
  %half = call i32 @dx.op.legacyF32ToF16(i32 130, float %f)
  ret void
}

define void @special_math(float %f, i32 %i) {
  %cos = call float @dx.op.unary.f32(i32 12, float %f)
  %sin = call float @dx.op.unary.f32(i32 13, float %f)
  %exp = call float @dx.op.unary.f32(i32 21, float %f)
  %log = call float @dx.op.unary.f32(i32 23, float %f)
  %sqrt = call float @dx.op.unary.f32(i32 24, float %f)
  %rsqrt = call float @dx.op.unary.f32(i32 25, float %f)
  %div = call %TwoInts @dx.op.binaryWithTwoOuts.i32(i32 43, i32 %i, i32 3)
  ret void
}

define void @memory(%Handle %h) {
  %cbuffer = call %CBufRet @dx.op.cbufferLoadLegacy.f32(i32 59, %Handle %h, i32 0)
  %buffer = call %ResRet @dx.op.bufferLoad.f32(i32 68, %Handle %h, i32 0, i32 0)
  %texture = call %ResRet @dx.op.textureLoad.f32(i32 66, %Handle %h, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0)
  %raw = call %ResRet @dx.op.rawBufferLoad.f32(i32 139, %Handle %h, i32 0, i32 0, i8 15, i32 4)
  call void @dx.op.bufferStore.f32(i32 69, %Handle %h, i32 0, i32 0, float 0.0, float 0.0, float 0.0, float 0.0, i8 15)
  call void @dx.op.textureStore.f32(i32 67, %Handle %h, i32 0, i32 0, i32 0, float 0.0, float 0.0, float 0.0, float 0.0, i8 15)
  ret void
}

define void @sampling(%Handle %h, %Handle %s) {
  %sample = call %ResRet @dx.op.sample.f32(i32 60, %Handle %h, %Handle %s, float 0.0, float 0.0, float 0.0, float 0.0, i32 0, i32 0, i32 0, float 0.0)
  %level = call %ResRet @dx.op.sampleLevel.f32(i32 62, %Handle %h, %Handle %s, float 0.0, float 0.0, float 0.0, float 0.0, i32 0, i32 0, i32 0, float 0.0)
  %gather = call %ResRet @dx.op.textureGather.f32(i32 73, %Handle %h, %Handle %s, float 0.0, float 0.0, float 0.0, float 0.0, i32 0, i32 0, i32 0)
  %raw = call %ResRet @dx.op.textureGatherRaw.f32(i32 223, %Handle %h, %Handle %s, float 0.0, float 0.0, float 0.0, float 0.0, i32 0, i32 0, i32 0)
  ret void
}

define void @coordination(%Handle %h, float %f) {
  %atomic = call i32 @dx.op.atomicBinOp.i32(i32 78, %Handle %h, i32 0, i32 0, i32 0, i32 0, i32 1)
  %counter = call i32 @dx.op.bufferUpdateCounter(i32 70, %Handle %h, i8 1)
  call void @dx.op.barrier(i32 80, i32 9)
  call void @dx.op.barrierByMemoryType(i32 244, i32 3, i32 3)
  %wave = call float @dx.op.waveActiveOp.f32(i32 119, float %f, i8 0, i8 0)
  %quad = call float @dx.op.quadReadLaneAt.f32(i32 122, float %f, i32 0)
  %deriv = call float @dx.op.unary.f32(i32 83, float %f)
  %prefix = call i32 @dx.op.waveMultiPrefixBitCount(i32 167, i1 true, i32 0, i32 0, i32 0, i32 0)
  ret void
}

define void @bookkeeping(%Handle %h) {
  %handle = call %Handle @dx.op.createHandle(i32 57, i8 1, i32 0, i32 0, i1 false)
  %library = call %Handle @dx.op.createHandleForLib(i32 160, %Handle %h)
  %annotated = call %Handle @dx.op.annotateHandle(i32 216, %Handle %h, { i32, i32 } zeroinitializer)
  %bits = call float @dx.op.bitcastI32toF32(i32 126, i32 0)
  %input = call float @dx.op.loadInput.f32(i32 4, i32 0, i32 0, i8 0, i32 0)
  call void @dx.op.storeOutput.f32(i32 5, i32 0, i32 0, i8 0, float %input)
  %id = call i32 @dx.op.threadId.i32(i32 93, i32 0)
  %dimensions = call i32 @dx.op.getDimensions(i32 72, %Handle %h, i32 0)
  call void @dx.op.future(i32 9999)
  %ordinary = call float @not.dx.op.unary.f32(i32 6, float 0.0)
  ret void
}
