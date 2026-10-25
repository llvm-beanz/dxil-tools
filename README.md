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
