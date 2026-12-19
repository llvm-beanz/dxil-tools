#!/usr/bin/env python3
#
# This file is distributed under the University of Illinois Open Source
# License. See LICENSE.TXT for details.

"""Generate dxil-analyze-compatible statistics using spirv-dis from PATH."""

import argparse
import json
import os
import re
import subprocess
import sys


COUNTERS = (
    "instruction_count",
    "basic_block_count",
    "alu_count",
    "special_math_count",
    "memory_count",
    "memory_read_count",
    "memory_write_count",
    "texture_sampling_count",
    "coordination_count",
)

ALU_OPS = frozenset("""
    OpSNegate OpFNegate OpIAdd OpFAdd OpISub OpFSub OpIMul OpFMul
    OpVectorTimesScalar OpMatrixTimesScalar OpVectorTimesMatrix
    OpMatrixTimesVector OpMatrixTimesMatrix OpOuterProduct OpDot
    OpIAddCarry OpISubBorrow OpUMulExtended OpSMulExtended OpFmaKHR
    OpSDot OpUDot OpSUDot OpSDotAccSat OpUDotAccSat OpSUDotAccSat
    OpAny OpAll OpIsNan OpIsInf OpIsFinite OpIsNormal OpSignBitSet
    OpLessOrGreater OpOrdered OpUnordered OpLogicalEqual OpLogicalNotEqual
    OpLogicalOr OpLogicalAnd OpLogicalNot OpSelect OpIEqual OpINotEqual
    OpUGreaterThan OpSGreaterThan OpUGreaterThanEqual OpSGreaterThanEqual
    OpULessThan OpSLessThan OpULessThanEqual OpSLessThanEqual
    OpFOrdEqual OpFUnordEqual OpFOrdNotEqual OpFUnordNotEqual
    OpFOrdLessThan OpFUnordLessThan OpFOrdGreaterThan OpFUnordGreaterThan
    OpFOrdLessThanEqual OpFUnordLessThanEqual
    OpFOrdGreaterThanEqual OpFUnordGreaterThanEqual
    OpShiftRightLogical OpShiftRightArithmetic OpShiftLeftLogical
    OpBitwiseOr OpBitwiseXor OpBitwiseAnd OpNot OpBitFieldInsert
    OpBitFieldSExtract OpBitFieldUExtract OpBitReverse OpBitCount
    OpConvertFToU OpConvertFToS OpConvertSToF OpConvertUToF
    OpUConvert OpSConvert OpFConvert OpQuantizeToF16
    OpSatConvertSToU OpSatConvertUToS
    OpAccessChain OpInBoundsAccessChain OpPtrAccessChain OpInBoundsPtrAccessChain
    OpUntypedAccessChainKHR OpUntypedInBoundsAccessChainKHR
    OpUntypedPtrAccessChainKHR OpUntypedInBoundsPtrAccessChainKHR
    OpImageTexelPointer OpPtrEqual OpPtrNotEqual OpPtrDiff
    OpCooperativeMatrixMulAddKHR OpCooperativeMatrixMulAddNV
    OpCooperativeMatrixConvertNV OpCooperativeMatrixReduceNV
    OpSubgroupMatrixMultiplyAccumulateINTEL
""".split())

SPECIAL_MATH_OPS = frozenset("""
    OpUDiv OpSDiv OpFDiv OpUMod OpSRem OpSMod OpFRem OpFMod
""".split())

MEMORY_READ_OPS = frozenset("""
    OpImageRead OpImageFetch OpImageSparseRead OpImageSparseFetch
    OpCooperativeMatrixLoadKHR OpCooperativeMatrixLoadNV
    OpSubgroupBlockReadINTEL OpSubgroupImageBlockReadINTEL
    OpSubgroupImageMediaBlockReadINTEL OpSubgroup2DBlockLoadINTEL
    OpSubgroup2DBlockLoadTransformINTEL OpSubgroup2DBlockLoadTransposeINTEL
    OpSubgroupBlockPrefetchINTEL OpSubgroup2DBlockPrefetchINTEL
""".split())

MEMORY_WRITE_OPS = frozenset("""
    OpImageWrite OpCooperativeMatrixStoreKHR OpCooperativeMatrixStoreNV
    OpSubgroupBlockWriteINTEL OpSubgroupImageBlockWriteINTEL
    OpSubgroupImageMediaBlockWriteINTEL OpSubgroup2DBlockStoreINTEL
""".split())

DEBUG_OPS = frozenset("""
    OpSourceContinued OpSource OpSourceExtension OpName OpMemberName
    OpString OpLine OpNoLine OpModuleProcessed
""".split())

HANDLE_TYPES = frozenset("""
    OpTypeImage OpTypeSampler OpTypeSampledImage
    OpTypeAccelerationStructureKHR OpTypeAccelerationStructureNV
    OpTypeRayQueryKHR
""".split())

GLSL_ALU = frozenset("""
    Round RoundEven Trunc FAbs SAbs FSign SSign Floor Ceil Fract
    Radians Degrees Determinant Modf ModfStruct FMin UMin SMin FMax UMax SMax
    FClamp UClamp SClamp FMix IMix Step SmoothStep Fma Frexp FrexpStruct Ldexp
    PackSnorm4x8 PackUnorm4x8 PackSnorm2x16 PackUnorm2x16 PackHalf2x16
    UnpackSnorm2x16 UnpackUnorm2x16 UnpackHalf2x16 UnpackSnorm4x8 UnpackUnorm4x8
    Cross FaceForward Reflect FindILsb FindSMsb FindUMsb NMin NMax NClamp
""".split())

GLSL_SPECIAL_MATH = frozenset("""
    Sin Cos Tan Asin Acos Atan Sinh Cosh Tanh Asinh Acosh Atanh Atan2
    Pow Exp Log Exp2 Log2 Sqrt InverseSqrt MatrixInverse Length Distance
    Normalize Refract
""".split())

OPENCL_ALU = frozenset("""
    ceil copysign fabs fdim floor fma fmax fmin fract frexp ilogb ldexp logb
    mad maxmag minmag modf nan nextafter rint round trunc fclamp degrees
    fmax_common fmin_common mix radians step smoothstep sign cross
    s_abs s_abs_diff s_add_sat u_add_sat s_hadd u_hadd s_rhadd u_rhadd
    s_clamp u_clamp clz ctz s_mad_hi u_mad_sat s_mad_sat s_max u_max s_min
    u_min s_mul_hi rotate s_sub_sat u_sub_sat u_upsample s_upsample popcount
    s_mad24 u_mad24 s_mul24 u_mul24 bitselect select u_abs u_abs_diff
    u_mul_hi u_mad_hi
""".split())

OPENCL_SPECIAL_MATH = frozenset("""
    acos acosh acospi asin asinh asinpi atan atan2 atanh atanpi atan2pi cbrt
    cos cosh cospi erfc erf exp exp2 exp10 expm1 fmod hypot lgamma lgamma_r
    log log2 log10 log1p pow pown powr remainder remquo rootn rsqrt
    sin sincos sinh sinpi sqrt tan tanh tanpi tgamma divide recip
    distance length normalize fast_distance fast_length fast_normalize
""".split())

EXT_INST_OPS = frozenset(("OpExtInst", "OpExtInstWithForwardRefsKHR"))

# Keep quoted strings intact, including embedded newlines and escaped quotes.
TOKENS = re.compile(r'"(?:\\.|[^"\\])*"|;[^\n]*|\n|[^\s";]+', re.DOTALL)


def instructions(text):
    tokens = []
    for match in TOKENS.finditer(text + "\n"):
        token = match.group()
        if token.startswith(";"):
            continue
        if token != "\n":
            tokens.append(token)
            continue
        if not tokens:
            continue
        result = None
        if len(tokens) >= 3 and tokens[1] == "=":
            result, tokens = tokens[0], tokens[2:]
        if not tokens[0].startswith("Op"):
            raise ValueError("unrecognized spirv-dis instruction: " + " ".join(tokens))
        yield result, tokens[0], tokens[1:]
        tokens = []


def string_literal(token):
    if not (token.startswith('"') and token.endswith('"')):
        raise ValueError("expected a SPIR-V string literal: " + token)
    return re.sub(r'\\(["\\])', r"\1", token[1:-1])


def empty_counts():
    return dict.fromkeys(COUNTERS, 0)


def memory_counters(read=False, write=False):
    if not (read or write):
        return ()
    return (
        ("memory_count",)
        + (("memory_read_count",) if read else ())
        + (("memory_write_count",) if write else ())
    )


class Analyzer:
    def __init__(self):
        self.names = {}
        self.entry_points = {}
        self.imports = {}
        self.pointer_types = {}
        self.value_types = {}
        self.handle_types = set()

    def is_memory_pointer(self, pointer):
        pointer_type = self.value_types.get(pointer)
        if pointer_type not in self.pointer_types:
            raise ValueError("cannot determine storage class of pointer " + pointer)
        storage, pointee = self.pointer_types[pointer_type]
        return storage not in ("Input", "Output") and pointee not in self.handle_types

    def classify(self, opcode, operands):
        if opcode in ALU_OPS:
            return ("alu_count",)
        if opcode in SPECIAL_MATH_OPS:
            return ("special_math_count",)
        if opcode == "OpLoad":
            if operands[0] in self.handle_types:
                return ()
            return memory_counters(read=self.is_memory_pointer(operands[1]))
        if opcode == "OpStore":
            if self.value_types.get(operands[1]) in self.handle_types:
                return ()
            return memory_counters(write=self.is_memory_pointer(operands[0]))
        if opcode in ("OpCopyMemory", "OpCopyMemorySized"):
            return memory_counters(
                read=self.is_memory_pointer(operands[1]),
                write=self.is_memory_pointer(operands[0]),
            )
        if opcode in MEMORY_READ_OPS:
            return memory_counters(read=True)
        if opcode in MEMORY_WRITE_OPS:
            return memory_counters(write=True)
        if opcode in ("OpGroupAsyncCopy", "OpUntypedGroupAsyncCopyKHR"):
            return memory_counters(read=True, write=True)
        if opcode == "OpImageQueryLod" or opcode.startswith((
            "OpImageSample", "OpImageSparseSample", "OpImageGather",
            "OpImageDrefGather", "OpImageSparseGather", "OpImageSparseDrefGather",
        )):
            return ("texture_sampling_count",)
        if opcode.startswith((
            "OpAtomic", "OpGroup", "OpSubgroup", "OpDPdx", "OpDPdy", "OpFwidth",
            "OpControlBarrier",
        )) or opcode in ("OpMemoryBarrier", "OpNamedBarrierInitialize", "OpMemoryNamedBarrier"):
            return ("coordination_count",)
        if opcode in EXT_INST_OPS:
            instruction_set = self.imports.get(operands[1])
            instruction = operands[2]
            if instruction_set == "GLSL.std.450":
                if instruction in GLSL_ALU:
                    return ("alu_count",)
                if instruction in GLSL_SPECIAL_MATH:
                    return ("special_math_count",)
            elif instruction_set == "OpenCL.std":
                for prefix in ("native_", "half_"):
                    if instruction.startswith(prefix):
                        instruction = instruction[len(prefix):]
                        break
                if instruction in OPENCL_ALU:
                    return ("alu_count",)
                if instruction in OPENCL_SPECIAL_MATH:
                    return ("special_math_count",)
                if instruction.startswith(("vload", "vloada_")):
                    return memory_counters(read=True)
                if instruction.startswith(("vstore", "vstorea_")):
                    return memory_counters(write=True)
        return ()

    def analyze(self, text):
        functions = []
        current = None
        in_block = False
        for result, opcode, operands in instructions(text):
            if result is not None and operands:
                self.value_types[result] = operands[0]
            if opcode == "OpName":
                self.names[operands[0]] = string_literal(operands[1])
            elif opcode == "OpEntryPoint":
                self.entry_points.setdefault(operands[1], string_literal(operands[2]))
            elif opcode == "OpExtInstImport":
                self.imports[result] = string_literal(operands[0])
            elif opcode == "OpTypePointer":
                self.pointer_types[result] = (operands[0], operands[1])
            elif opcode == "OpTypeUntypedPointerKHR":
                self.pointer_types[result] = (operands[0], None)
            elif opcode in HANDLE_TYPES:
                self.handle_types.add(result)

            if opcode == "OpFunction":
                if current is not None:
                    raise ValueError("nested OpFunction")
                function_id = result
                current = empty_counts()
                in_block = False
            elif opcode == "OpFunctionEnd":
                if current is None:
                    raise ValueError("OpFunctionEnd outside a function")
                if current["basic_block_count"]:
                    current["name"] = self.names.get(
                        function_id, self.entry_points.get(function_id, function_id)
                    )
                    functions.append(current)
                current = None
                in_block = False
            elif opcode == "OpLabel":
                if current is None:
                    raise ValueError("OpLabel outside a function")
                current["basic_block_count"] += 1
                in_block = True
            elif in_block and opcode not in DEBUG_OPS:
                if opcode in EXT_INST_OPS:
                    instruction_set = self.imports.get(operands[1], "")
                    if instruction_set == "DebugInfo" or ".DebugInfo." in instruction_set:
                        continue
                current["instruction_count"] += 1
                for counter in self.classify(opcode, operands):
                    current[counter] += 1

        if current is not None:
            raise ValueError("function is missing OpFunctionEnd")
        report = empty_counts()
        for function in functions:
            for counter in COUNTERS:
                report[counter] += function[counter]
        report["functions"] = functions
        return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", nargs="?", default="-", help="input SPIR-V (default: stdin)")
    parser.add_argument("-o", default="-", metavar="filename", help="output JSON (default: stdout)")
    args = parser.parse_args()

    try:
        filename = "-" if args.input == "-" else os.path.abspath(args.input)
        result = subprocess.run(
            ["spirv-dis", "--no-color", "--no-header", "--no-indent", "--raw-id", filename],
            stdin=sys.stdin.buffer if filename == "-" else subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
        )
        if result.stderr:
            sys.stderr.write(result.stderr)
        if result.returncode:
            parser.exit(1, f"{parser.prog}: spirv-dis failed with status {result.returncode}\n")
        report = Analyzer().analyze(result.stdout)
        output = json.dumps(report, indent=2, sort_keys=True) + "\n"
        if args.o == "-":
            sys.stdout.write(output)
            sys.stdout.flush()
        else:
            with open(args.o, "w", encoding="utf-8") as f:
                f.write(output)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{parser.prog}: error: {error}\n")


if __name__ == "__main__":
    main()
