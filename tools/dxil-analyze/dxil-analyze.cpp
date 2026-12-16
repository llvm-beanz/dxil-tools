//===-- dxil-analyze.cpp - Static DXIL analysis ----------------------===//
//
// This file is distributed under the University of Illinois Open Source
// License. See LICENSE.TXT for details.
//
//===----------------------------------------------------------------------===//

#include "dxil/Bitcode/ReaderWriter.h"
#include "dxil/IR/CallSite.h"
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

namespace {

enum class Category {
  Other,
  ALU,
  SpecialMath,
  MemoryRead,
  MemoryWrite,
  MemoryReadWrite,
  TextureSampling,
  Coordination,
};

struct Statistics {
  uint64_t InstructionCount = 0;
  uint64_t BasicBlockCount = 0;
  uint64_t ALUCount = 0;
  uint64_t SpecialMathCount = 0;
  uint64_t MemoryCount = 0;
  uint64_t MemoryReadCount = 0;
  uint64_t MemoryWriteCount = 0;
  uint64_t TextureSamplingCount = 0;
  uint64_t CoordinationCount = 0;

  void count(Category C) {
    ++InstructionCount;
    switch (C) {
    case Category::Other:
      break;
    case Category::ALU:
      ++ALUCount;
      break;
    case Category::SpecialMath:
      ++SpecialMathCount;
      break;
    case Category::MemoryRead:
    case Category::MemoryWrite:
    case Category::MemoryReadWrite:
      ++MemoryCount;
      MemoryReadCount += C != Category::MemoryWrite;
      MemoryWriteCount += C != Category::MemoryRead;
      break;
    case Category::TextureSampling:
      ++TextureSamplingCount;
      break;
    case Category::Coordination:
      ++CoordinationCount;
      break;
    }
  }

  void add(const Statistics &S) {
    InstructionCount += S.InstructionCount;
    BasicBlockCount += S.BasicBlockCount;
    ALUCount += S.ALUCount;
    SpecialMathCount += S.SpecialMathCount;
    MemoryCount += S.MemoryCount;
    MemoryReadCount += S.MemoryReadCount;
    MemoryWriteCount += S.MemoryWriteCount;
    TextureSamplingCount += S.TextureSamplingCount;
    CoordinationCount += S.CoordinationCount;
  }

  json::Object toJSON() const {
    return json::Object{{"instruction_count", InstructionCount},
                        {"basic_block_count", BasicBlockCount},
                        {"alu_count", ALUCount},
                        {"special_math_count", SpecialMathCount},
                        {"memory_count", MemoryCount},
                        {"memory_read_count", MemoryReadCount},
                        {"memory_write_count", MemoryWriteCount},
                        {"texture_sampling_count", TextureSamplingCount},
                        {"coordination_count", CoordinationCount}};
  }
};

// Opcode numbers are defined by the DXIL ABI, independently of the overloaded
// dx.op.* function names.
Category classifyDXILOpcode(uint32_t Opcode) {
  switch (Opcode) {
  case 6:   // FAbs
  case 7:   // Saturate
  case 8:   // IsNaN
  case 9:   // IsInf
  case 10:  // IsFinite
  case 11:  // IsNormal
  case 22:  // Frc
  case 26:  // Round_ne
  case 27:  // Round_ni
  case 28:  // Round_pi
  case 29:  // Round_z
  case 30:  // Bfrev
  case 31:  // Countbits
  case 32:  // FirstbitLo
  case 33:  // FirstbitHi
  case 34:  // FirstbitSHi
  case 35:  // FMax
  case 36:  // FMin
  case 37:  // IMax
  case 38:  // IMin
  case 39:  // UMax
  case 40:  // UMin
  case 41:  // IMul
  case 42:  // UMul
  case 44:  // UAddc
  case 45:  // USubb
  case 46:  // FMad
  case 47:  // Fma
  case 48:  // IMad
  case 49:  // UMad
  case 50:  // Msad
  case 51:  // Ibfe
  case 52:  // Ubfe
  case 53:  // Bfi
  case 54:  // Dot2
  case 55:  // Dot3
  case 56:  // Dot4
  case 130: // LegacyF32ToF16
  case 131: // LegacyF16ToF32
  case 132: // LegacyDoubleToFloat
  case 133: // LegacyDoubleToSInt32
  case 134: // LegacyDoubleToUInt32
  case 162: // Dot2AddHalf
  case 163: // Dot4AddI8Packed
  case 164: // Dot4AddU8Packed
  case 219: // Unpack4x8
  case 220: // Pack4x8
  case 309: // VectorReduceAnd
  case 310: // VectorReduceOr
  case 311: // FDot
  case 322: // LinAlgMatrixMultiplyAccumulate
  case 324: // LinAlgCopyConvertMatrix
  case 334: // LinAlgMatrixMultiply
  case 335: // LinAlgMatrixAccumulate
  case 336: // LinAlgMatVecMul
  case 337: // LinAlgMatVecMulAdd
  case 340: // LinAlgMatrixOuterProduct
  case 341: // LinAlgConvert
    return Category::ALU;
  case 12: // Cos
  case 13: // Sin
  case 14: // Tan
  case 15: // Acos
  case 16: // Asin
  case 17: // Atan
  case 18: // Hcos
  case 19: // Hsin
  case 20: // Htan
  case 21: // Exp
  case 23: // Log
  case 24: // Sqrt
  case 25: // Rsqrt
  case 43: // UDiv
    return Category::SpecialMath;
  case 58:  // CBufferLoad
  case 59:  // CBufferLoadLegacy
  case 66:  // TextureLoad
  case 68:  // BufferLoad
  case 139: // RawBufferLoad
  case 288: // HitObject_LoadLocalRootTableConstant
  case 303: // RawBufferVectorLoad
  case 325: // LinAlgMatrixLoadFromDescriptor
  case 326: // LinAlgMatrixLoadFromMemory
    return Category::MemoryRead;
  case 67:  // TextureStore
  case 69:  // BufferStore
  case 140: // RawBufferStore
  case 174: // WriteSamplerFeedback
  case 175: // WriteSamplerFeedbackBias
  case 176: // WriteSamplerFeedbackLevel
  case 177: // WriteSamplerFeedbackGrad
  case 225: // TextureStoreSample
  case 304: // RawBufferVectorStore
  case 331: // LinAlgMatrixStoreToDescriptor
  case 332: // LinAlgMatrixStoreToMemory
    return Category::MemoryWrite;
  case 338: // LinAlgMatrixAccumulateToDescriptor
  case 339: // LinAlgMatrixAccumulateToMemory
  case 342: // LinAlgVectorAccumulateToDescriptor
    return Category::MemoryReadWrite;
  case 60:  // Sample
  case 61:  // SampleBias
  case 62:  // SampleLevel
  case 63:  // SampleGrad
  case 64:  // SampleCmp
  case 65:  // SampleCmpLevelZero
  case 73:  // TextureGather
  case 74:  // TextureGatherCmp
  case 81:  // CalculateLOD
  case 223: // TextureGatherRaw
  case 224: // SampleCmpLevel
  case 254: // SampleCmpGrad
  case 255: // SampleCmpBias
    return Category::TextureSampling;
  case 70:  // BufferUpdateCounter
  case 78:  // AtomicBinOp
  case 79:  // AtomicCompareExchange
  case 80:  // Barrier
  case 83:  // DerivCoarseX
  case 84:  // DerivCoarseY
  case 85:  // DerivFineX
  case 86:  // DerivFineY
  case 110: // WaveIsFirstLane
  case 111: // WaveGetLaneIndex
  case 112: // WaveGetLaneCount
  case 113: // WaveAnyTrue
  case 114: // WaveAllTrue
  case 115: // WaveActiveAllEqual
  case 116: // WaveActiveBallot
  case 117: // WaveReadLaneAt
  case 118: // WaveReadLaneFirst
  case 119: // WaveActiveOp
  case 120: // WaveActiveBit
  case 121: // WavePrefixOp
  case 122: // QuadReadLaneAt
  case 123: // QuadOp
  case 135: // WaveAllBitCount
  case 136: // WavePrefixBitCount
  case 165: // WaveMatch
  case 166: // WaveMultiPrefixOp
  case 167: // WaveMultiPrefixBitCount
  case 222: // QuadVote
  case 240: // IncrementOutputCount
  case 241: // OutputComplete
  case 243: // FinishedCrossGroupSharing
  case 244: // BarrierByMemoryType
  case 245: // BarrierByMemoryHandle
  case 246: // BarrierByNodeRecordHandle
  case 268: // MaybeReorderThread
  case 312: // GetGroupWaveIndex
  case 313: // GetGroupWaveCount
    return Category::Coordination;
  default:
    return Category::Other;
  }
}

Category classifyLLVMIntrinsic(::dxil::Intrinsic::ID ID) {
  namespace Intrinsic = ::dxil::Intrinsic;
  switch (ID) {
  case Intrinsic::fma:
  case Intrinsic::fmuladd:
  case Intrinsic::fabs:
  case Intrinsic::minnum:
  case Intrinsic::maxnum:
  case Intrinsic::copysign:
  case Intrinsic::floor:
  case Intrinsic::ceil:
  case Intrinsic::trunc:
  case Intrinsic::rint:
  case Intrinsic::nearbyint:
  case Intrinsic::round:
  case Intrinsic::canonicalize:
  case Intrinsic::bswap:
  case Intrinsic::ctpop:
  case Intrinsic::ctlz:
  case Intrinsic::cttz:
  case Intrinsic::sadd_with_overflow:
  case Intrinsic::uadd_with_overflow:
  case Intrinsic::ssub_with_overflow:
  case Intrinsic::usub_with_overflow:
  case Intrinsic::smul_with_overflow:
  case Intrinsic::umul_with_overflow:
    return Category::ALU;
  case Intrinsic::sqrt:
  case Intrinsic::powi:
  case Intrinsic::sin:
  case Intrinsic::cos:
  case Intrinsic::pow:
  case Intrinsic::log:
  case Intrinsic::log10:
  case Intrinsic::log2:
  case Intrinsic::exp:
  case Intrinsic::exp2:
    return Category::SpecialMath;
  case Intrinsic::memcpy:
  case Intrinsic::memmove:
    return Category::MemoryReadWrite;
  case Intrinsic::memset:
    return Category::MemoryWrite;
  default:
    return Category::Other;
  }
}

Expected<Category> classifyInstruction(const ::dxil::Instruction &I) {
  using ::dxil::Instruction;
  switch (I.getOpcode()) {
  case Instruction::Add:
  case Instruction::FAdd:
  case Instruction::Sub:
  case Instruction::FSub:
  case Instruction::Mul:
  case Instruction::FMul:
  case Instruction::Shl:
  case Instruction::LShr:
  case Instruction::AShr:
  case Instruction::And:
  case Instruction::Or:
  case Instruction::Xor:
  case Instruction::GetElementPtr:
  case Instruction::ICmp:
  case Instruction::FCmp:
  case Instruction::Select:
  case Instruction::Trunc:
  case Instruction::ZExt:
  case Instruction::SExt:
  case Instruction::FPToUI:
  case Instruction::FPToSI:
  case Instruction::UIToFP:
  case Instruction::SIToFP:
  case Instruction::FPTrunc:
  case Instruction::FPExt:
    return Category::ALU;
  case Instruction::UDiv:
  case Instruction::SDiv:
  case Instruction::FDiv:
  case Instruction::URem:
  case Instruction::SRem:
  case Instruction::FRem:
    return Category::SpecialMath;
  case Instruction::Load:
    return cast<::dxil::LoadInst>(I).isAtomic() ? Category::Coordination
                                                : Category::MemoryRead;
  case Instruction::Store:
    return cast<::dxil::StoreInst>(I).isAtomic() ? Category::Coordination
                                                 : Category::MemoryWrite;
  case Instruction::AtomicCmpXchg:
  case Instruction::AtomicRMW:
  case Instruction::Fence:
    return Category::Coordination;
  default:
    break;
  }

  ::dxil::ImmutableCallSite Call(&I);
  if (!Call)
    return Category::Other;
  const auto *Callee =
      dyn_cast<::dxil::Function>(Call.getCalledValue()->stripPointerCasts());
  if (!Callee)
    return Category::Other;
  if (!Callee->getName().starts_with("dx.op."))
    return classifyLLVMIntrinsic(Callee->getIntrinsicID());

  const auto *Opcode = Call.arg_empty()
                           ? nullptr
                           : dyn_cast<::dxil::ConstantInt>(Call.getArgument(0));
  if (!Opcode || !Opcode->getType()->isIntegerTy(32))
    return createStringError(inconvertibleErrorCode(),
                             "DXIL call to '%s' in function '%s' must have a "
                             "constant i32 opcode",
                             Callee->getName().str().c_str(),
                             Call.getCaller()->getName().str().c_str());
  return classifyDXILOpcode(Opcode->getZExtValue());
}

} // namespace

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

  Statistics Total;
  json::Array Functions;
  for (const ::dxil::Function &F : *M) {
    if (F.isDeclaration())
      continue;
    Statistics Counts;
    Counts.BasicBlockCount = F.size();
    for (const ::dxil::Instruction &I : ::dxil::inst_range(F))
      if (!isa<::dxil::DbgInfoIntrinsic>(I))
        Counts.count(ExitOnErr(classifyInstruction(I)));
    Total.add(Counts);
    json::Object Function = Counts.toJSON();
    Function["name"] = F.getName();
    Functions.emplace_back(std::move(Function));
  }
  json::Object Report = Total.toJSON();
  Report["functions"] = std::move(Functions);

  std::error_code EC;
  ToolOutputFile Out(OutputFilename, EC, sys::fs::OF_Text);
  if (EC) {
    errs() << argv[0] << ": " << OutputFilename << ": " << EC.message() << '\n';
    return 1;
  }
  {
    json::OStream JSON(Out.os(), 2);
    JSON.value(std::move(Report));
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
