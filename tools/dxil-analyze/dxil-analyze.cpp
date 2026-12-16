//===-- dxil-analyze.cpp - Static DXIL analysis ----------------------===//
//
// This file is distributed under the University of Illinois Open Source
// License. See LICENSE.TXT for details.
//
//===----------------------------------------------------------------------===//

#include "dxil/Bitcode/ReaderWriter.h"
#include "dxil/IR/InstIterator.h"
#include "dxil/IR/IntrinsicInst.h"
#include "dxil/IR/LLVMContext.h"
#include "dxil/IR/Module.h"
#include "llvm/Object/DXContainer.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/JSON.h"
#include "llvm/Support/MemoryBuffer.h"
#include "llvm/Support/ToolOutputFile.h"
#include <cstdint>

using namespace llvm;

static cl::opt<std::string>
    InputFilename(cl::Positional, cl::desc("<input bitcode or DXContainer>"),
                  cl::init("-"));

static cl::opt<std::string>
    OutputFilename("o", cl::desc("Output filename (default: stdout)"),
                   cl::value_desc("filename"), cl::init("-"));

int main(int argc, char **argv) {
  InitLLVM X(argc, argv);
  cl::ParseCommandLineOptions(argc, argv, "DXIL static program analysis\n");
  ::dxil::LLVMContext Context;

  ExitOnError ExitOnErr((Twine(argv[0]) + ": " + InputFilename + ": ").str());
  auto Buffer =
      ExitOnErr(errorOrToExpected(MemoryBuffer::getFileOrSTDIN(InputFilename)));
  MemoryBufferRef BitcodeData = Buffer->getMemBufferRef();
  if (Buffer->getBuffer().starts_with("DXBC")) {
    auto Container = ExitOnErr(object::DXContainer::create(BitcodeData));
    const auto &DXIL = Container.getDXIL(/*Debug=*/false);
    if (!DXIL) {
      errs() << argv[0] << ": " << InputFilename
             << ": container does not contain a DXIL part\n";
      return 1;
    }
    BitcodeData =
        MemoryBufferRef(StringRef(DXIL->second, DXIL->first.Bitcode.Size),
                        Buffer->getBufferIdentifier());
  }
  auto M = ExitOnErr(
      errorOrToExpected(::dxil::parseBitcodeFile(BitcodeData, Context)));

  uint64_t Total = 0;
  json::Array Functions;
  for (const ::dxil::Function &F : *M) {
    if (F.isDeclaration())
      continue;
    uint64_t Count = 0;
    for (const ::dxil::Instruction &I : ::dxil::inst_range(F))
      if (!isa<::dxil::DbgInfoIntrinsic>(I))
        ++Count;
    Total += Count;
    Functions.emplace_back(
        json::Object{{"name", F.getName()}, {"instruction_count", Count}});
  }

  std::error_code EC;
  ToolOutputFile Out(OutputFilename, EC, sys::fs::OF_Text);
  if (EC) {
    errs() << argv[0] << ": " << OutputFilename << ": " << EC.message() << '\n';
    return 1;
  }
  {
    json::OStream JSON(Out.os(), 2);
    JSON.object([&] {
      JSON.attribute("instruction_count", Total);
      JSON.attribute("functions", std::move(Functions));
    });
  }
  Out.os() << '\n';
  Out.os().flush();
  if (Out.os().has_error()) {
    EC = Out.os().error();
    Out.os().clear_error();
    errs() << argv[0] << ": " << OutputFilename << ": " << EC.message() << '\n';
    return 1;
  }
  Out.keep();
  return 0;
}
