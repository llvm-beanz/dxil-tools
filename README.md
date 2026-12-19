# DXIL Tools

This repository contains a stripped down and frozen copy of LLVM 3.7's IR and
bitcode libraries to work with DXIL bitcode. The library builds as an external
sub-project of LLVM and uses LLVM's Support, ADT, MC, and Object libraries as
well as testing infrastructure to limit the required support surface area for
DXIL tooling.

## Building

This project builds as an external project to the LLVM build system. It does not
support standalone building. A CMake cache script is provided for convienence
and can be used as described below.

```shell
cmake -G Ninja -Bbuild \
  -C <path to dxil-tools>/cmake/caches/DXILTools.cmake \
  <path to llvm-project>/llvm
```

## Static analysis

`dxil-analyze` reads raw DXIL bitcode or a DXContainer and writes JSON to stdout,
or to a file specified with `-o`. Input defaults to stdin.

```shell
dxil-analyze shader.dxil
dxil-analyze shader.bc -o analysis.json
```

The report contains module-wide counters and a `functions` array with the same
counters and a `name` for each defined function, in module order.
Declarations are omitted. Each IR instruction counts once, including calls and
terminators, but excluding `llvm.dbg.declare` and `llvm.dbg.value` intrinsics.
Instructions carrying debug locations still count. These are static counts over
all function bodies, not estimates of runtime execution frequency.

| Counter | Meaning |
| ------- | ------- |
| `instruction_count` | All non-debug IR instructions |
| `basic_block_count` | All basic blocks, including unreachable blocks |
| `alu_count` | Arithmetic, bit operations, comparisons, selection, address calculations, and numeric conversions |
| `special_math_count` | Division, remainder, reciprocal square root, square root, powers, logarithms, exponentials, and trigonometry |
| `memory_count` | Non-atomic memory operations, including constant-buffer, buffer, texture, and group-shared loads/stores |
| `memory_read_count` | Memory operations that read |
| `memory_write_count` | Memory operations that write |
| `texture_sampling_count` | Texture sampling, gathering, and LOD calculation |
| `coordination_count` | Atomics, fences/barriers, wave/quad operations, derivatives, and cross-thread coordination |

DXIL operations are classified by their constant `i32` opcode argument, not the
overloaded `dx.op.*` function name. LLVM instructions and recognized LLVM
intrinsics are classified by the same semantics. A vector operation counts once,
not once per lane.

The five instruction categories are disjoint, but do not cover every instruction.
Control flow, ordinary calls, shader inputs/outputs and system-value queries,
resource-handle creation/annotation, representation-only casts, and vector/SSA
bookkeeping contribute only to `instruction_count`. Unclassified or unknown DXIL
opcodes also contribute only to that total. Malformed DXIL calls without a
constant `i32` opcode are rejected.

Atomics count only as coordination, not memory. Memory copies/moves count once
in `memory_count` and once in each read/write subtotal; memory sets count as
writes. Sampler-feedback writes count as memory writes, not sampling. These
counters describe IR operations rather than predicted hardware instruction
counts or execution costs.

```json
{
  "alu_count": 0,
  "basic_block_count": 1,
  "coordination_count": 0,
  "functions": [
    {
      "alu_count": 0,
      "basic_block_count": 1,
      "coordination_count": 0,
      "instruction_count": 1,
      "memory_count": 0,
      "memory_read_count": 0,
      "memory_write_count": 0,
      "name": "main",
      "special_math_count": 0,
      "texture_sampling_count": 0
    }
  ],
  "instruction_count": 1,
  "memory_count": 0,
  "memory_read_count": 0,
  "memory_write_count": 0,
  "special_math_count": 0,
  "texture_sampling_count": 0
}
```

### SPIR-V analysis

`tools/spirv-analyze.py` produces the same JSON counters for SPIR-V, using
`spirv-dis` from `PATH`. It requires Python 3 and SPIRV-Tools, but no Python
packages or LLVM build.

```shell
python3 tools/spirv-analyze.py shader.spv
python3 tools/spirv-analyze.py shader.spv -o analysis.json
cat shader.spv | python3 tools/spirv-analyze.py
```

Function names come from `OpName`, falling back to an entry-point name or the
numeric SPIR-V ID (for example, `%42`). Declarations without blocks are omitted.
Only instructions inside function blocks are counted: `OpFunction`,
`OpFunctionParameter`, `OpFunctionEnd`, and `OpLabel` are not instructions in the
total; labels contribute to `basic_block_count`. Merge instructions contribute
to the instruction total, just like other control-flow bookkeeping.

Core debug instructions and debug-info extended instructions are excluded.
Core SPIR-V, GLSL.std.450, and OpenCL.std operations are classified into the same
categories as DXIL. Loads/stores of shader inputs/outputs and resource handles
contribute only to the instruction total. Explicit image reads/fetches and
writes count as memory, not sampling; atomics count only as coordination.
Unclassified instructions and extension operations remain in the instruction
total without contributing to a category. Counts describe each IR's operations,
so equal source programs need not have equal DXIL and SPIR-V counts.

The SPIR-V regression tests require both `spirv-as` and `spirv-dis` on `PATH`;
they are skipped when these tools are unavailable.

### Automatic format detection

`tools/shader-analyze.py` detects the input format from its binary header, not
its filename extension, and forwards it to the appropriate analyzer:

```shell
python3 tools/shader-analyze.py shader.bin
python3 tools/shader-analyze.py shader.bin -o analysis.json
cat shader.bin | python3 tools/shader-analyze.py
```

It recognizes little- and big-endian SPIR-V, raw or wrapped DXIL bitcode, and
DXContainers. DXIL inputs use `dxil-analyze` from `PATH`; SPIR-V inputs use the
sibling `spirv-analyze.py` script, which requires `spirv-dis` on `PATH`.
Unknown formats are rejected without creating or changing the output file.
Backend JSON, diagnostics, and failure status are passed through.
