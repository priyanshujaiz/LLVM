# LLVM Load/Store Counter Pass
### Warm-up project for "Tightly-Coupled Data-Flow Integrity in RISC-V" (LFX)

## 1. Why this pass connects to the real project

Data-Flow Integrity (DFI) stops attackers from corrupting memory by
verifying at runtime that every access reads/writes only values permitted
by a statically-computed data-flow graph. The compiler side of a DFI
system needs, at minimum, four steps:

1. **Find every memory access** (loads and stores) — **this pass**.
2. Compute a reaching-definitions / points-to analysis.
3. Instrument each access with a check (tag comparison, shadow memory, or
   a custom RISC-V instruction).
4. Lower the checks to the RISC-V backend, optionally to tightly-coupled
   custom instructions.

This pass is step 1 in miniature: it proves you can write an LLVM pass,
walk a module's IR, classify instructions, and produce a reliable report —
the exact plumbing step 3 will build on.

## 2. Project structure

```
dfi-loadstore-pass/
├── README.md
├── pass/
│   ├── CMakeLists.txt         # out-of-tree build config
│   └── LoadStoreCounter.cpp   # the pass
├── test/
│   ├── sample.c               # main test: loads/stores across functions
│   ├── no_mem.c               # edge case: pure arithmetic, 0 loads/stores
│   ├── recursive.c            # edge case: recursive function, no double-count
│   └── check_no_mem.ll        # FileCheck regression test for no_mem edge case
└── scripts/
    └── run.sh                 # build + full automated test suite
```

## 3. Environment setup

You need LLVM **development headers** (`llvm-dev`), not just the `clang` binary.

**Ubuntu/Debian:**
```bash
sudo apt update
sudo apt install llvm-18 llvm-18-dev clang-18 cmake ninja-build
export PATH="/usr/lib/llvm-18/bin:$PATH"
```

**macOS (Homebrew):**
```bash
brew install llvm cmake ninja
export PATH="$(brew --prefix llvm)/bin:$PATH"
```

Verify:
```bash
clang --version && opt --version && llvm-config --version
```

> Any LLVM 14+ works. Match your distro or build from source for
> RISC-V backend work. The RISC-V GNU toolchain is not needed for this pass.

## 4. Build & run

```bash
git clone <your-repo-url> dfi-loadstore-pass
cd dfi-loadstore-pass
chmod +x scripts/run.sh
./scripts/run.sh
```

`run.sh` does:
1. **Configure** the out-of-tree CMake build (`find_package(LLVM REQUIRED CONFIG)`).
2. **Build** `LoadStoreCounter.cpp` into `build/libLoadStoreCounter.so`.
3. **Compile** each test source to LLVM IR at `-O0`, `-O1`, `-O2`.
4. **Run the pass** and validate — see §5.

## 5. Testing & validation

`run.sh` performs four automated checks:

### 5.1 Optimisation-level sweep (`sample.c` at O0 / O1 / O2)

```
opt -load-pass-plugin=./build/libLoadStoreCounter.so \
    -passes="load-store-counter" -disable-output test/sample_O0.ll
```

**O0 → O1**: counts drop sharply. `mem2reg` promotes alloca stack slots into
SSA registers, eliminating most load/store traffic.  
**O1 → O2**: counts can *rise*. `-O2` enables auto-vectorization and loop
unrolling — e.g. `sum_array` gets rewritten with SIMD vector loads — which
adds new memory instructions back into the IR.

The script asserts only the meaningful invariant: `O0 total > O1 total`.
O1→O2 direction is informational only. This is an important nuance for DFI
work — you must decide which IR stage to instrument at.

### 5.2 grep cross-check (primary correctness proof)

```bash
grep -c '= load '   test/sample_O0.ll   # raw IR load count
grep -c '  store '  test/sample_O0.ll   # raw IR store count
```

`run.sh` compares these numbers against the pass's reported totals and
fails loudly if they differ. This is your strongest correctness argument.

### 5.3 Edge case — pure arithmetic (`no_mem.c` at `-O1`)

`no_mem.c` contains only `x * x` style arithmetic. At `-O1`, `mem2reg`
eliminates all alloca traffic, so the pass **must** report:

```
=== Totals: 0 loads, 0 stores, 0 memory accesses across module ===
```

`run.sh` checks this automatically and exits non-zero on failure.

### 5.4 Edge case — recursive function (`recursive.c`)

Confirms the pass visits each function body exactly once (no re-entry,
no double-counting). Also exercises the "external declaration is skipped"
path (e.g., `printf` is a declaration — no body to iterate).

### 5.5 FileCheck regression test

```bash
llvm-lit test/check_no_mem.ll
```

`test/check_no_mem.ll` is an LLVM `lit`/`FileCheck` test that encodes the
no-memory expectation in a machine-checkable way — the kind of automated
testing LLVM upstream reviewers expect in real patches.

### Sample output (O0)

```
=== LoadStoreCounter: module 'test/sample.c' ===
  Function 'add':              4 loads,  3 stores,  7 total memory accesses
  Function 'sum_array':        5 loads,  3 stores,  8 total memory accesses
  Function 'increment_global': 1 loads,  1 stores,  2 total memory accesses
  Function 'main':             9 loads, 11 stores, 20 total memory accesses
=== Totals: 19 loads, 18 stores, 37 memory accesses across module ===
```

> Exact counts depend on your clang version's `-O0` codegen. Always
> cross-check with `grep` (§5.2) rather than trusting the printout alone.

## 6. Natural next steps

- Split into a `FunctionPass` + `ModulePass` aggregator wrapper.
- Add a `-lsc-verbose` command-line option for detail level.
- Classify accesses by **type/size** (needed for DFI tag granularity).
- Add a minimal **points-to / reaching-definitions pass** feeding from this inventory.
- Emit counts as **LLVM remarks** (`-Rpass=load-store-counter`) instead of `errs()`.

## 7. Proposal PDF outline

1. **Objective** — build the memory-access identification pass as the DFI instrumentation foundation.
2. **Background** — why DFI matters, why tightly-coupled RISC-V checks reduce overhead.
3. **What I built** — architecture diagram (`pass/ → IR → opt → report`), counts table from §5.
4. **How I tested it** — the four checks from §5 with actual numbers/screenshots.
5. **LLVM pass infrastructure** — new vs legacy PassManager, plugin interface, gotchas.
6. **Proposed timeline** — weeks 1-2: reaching definitions; weeks 3-5: instrumentation; weeks 6-8: RISC-V backend.
7. **Open questions** — 2-3 honest technical gaps (reviewers like seeing self-awareness).

Keep the PDF to 2-4 pages: dense with concrete evidence, not padded with theory.
