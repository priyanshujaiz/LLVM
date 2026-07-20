#include "llvm/IR/Function.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/PassManager.h"
#include "llvm/Passes/PassBuilder.h"
#include "llvm/Passes/PassPlugin.h"
#include "llvm/Support/raw_ostream.h"

using namespace llvm;

namespace {

struct LoadStoreCounter : public PassInfoMixin<LoadStoreCounter> {
  PreservedAnalyses run(Module &M, ModuleAnalysisManager &MAM) {
    uint64_t totalLoads  = 0;
    uint64_t totalStores = 0;

    errs() << "=== LoadStoreCounter: module '" << M.getName() << "' ===\n";

    for (Function &F : M) {
      // Skip external declarations — no body to iterate over.
      if (F.isDeclaration())
        continue;

      uint64_t loads  = 0;
      uint64_t stores = 0;

      for (Instruction &I : instructions(F)) {
        if (isa<LoadInst>(I))
          ++loads;
        else if (isa<StoreInst>(I))
          ++stores;
        // AtomicCmpXchgInst / AtomicRMWInst also touch memory.
        // Uncomment below to include them in a full DFI scope:
        // else if (isa<AtomicCmpXchgInst>(I) || isa<AtomicRMWInst>(I))
        //   ++stores;
      }

      errs() << "  Function '" << F.getName() << "': "
             << loads  << " loads, "
             << stores << " stores, "
             << (loads + stores) << " total memory accesses\n";

      totalLoads  += loads;
      totalStores += stores;
    }

    errs() << "=== Totals: " << totalLoads << " loads, " << totalStores
           << " stores, " << (totalLoads + totalStores)
           << " memory accesses across module ===\n";

    // Analysis-only pass — all existing analyses remain valid.
    return PreservedAnalyses::all();
  }

  // Tell opt to run us even when the IR is unchanged (no-op pipeline).
  static bool isRequired() { return true; }
};

} // namespace

// ---------------------------------------------------------------------------
// Plugin registration — new PassManager plugin interface
// ---------------------------------------------------------------------------
llvm::PassPluginLibraryInfo getLoadStoreCounterPluginInfo() {
  return {LLVM_PLUGIN_API_VERSION, "LoadStoreCounter", LLVM_VERSION_STRING,
          [](PassBuilder &PB) {
            PB.registerPipelineParsingCallback(
                [](StringRef Name, ModulePassManager &MPM,
                   ArrayRef<PassBuilder::PipelineElement>) {
                  if (Name == "load-store-counter") {
                    MPM.addPass(LoadStoreCounter());
                    return true;
                  }
                  return false;
                });
          }};
}

extern "C" LLVM_ATTRIBUTE_WEAK ::llvm::PassPluginLibraryInfo
llvmGetPassPluginInfo() {
  return getLoadStoreCounterPluginInfo();
}
