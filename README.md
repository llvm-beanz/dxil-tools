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

The report contains a module-wide `instruction_count` and a `functions` array
with a `name` and `instruction_count` for each defined function, in module order.
Declarations are omitted. Each IR instruction counts once, including calls and
terminators, but excluding `llvm.dbg.declare` and `llvm.dbg.value` intrinsics.
Instructions carrying debug locations still count. These are static counts over
all function bodies, not estimates of runtime execution frequency.

```json
{
  "instruction_count": 1,
  "functions": [
    {
      "name": "main",
      "instruction_count": 1
    }
  ]
}
```
