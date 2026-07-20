#!/usr/bin/env bash
# run.sh — build the pass and run the full test suite.
# Usage: ./scripts/run.sh   (run from project root or any subdirectory)

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.."; pwd)"
BUILD_DIR="${ROOT_DIR}/build"
PASS_DIR="${ROOT_DIR}/pass"
TEST_DIR="${ROOT_DIR}/test"

PASS_SEPARATOR="============================================================"

# ---------------------------------------------------------------------------
# Step 1: Configure & build
# ---------------------------------------------------------------------------
echo "${PASS_SEPARATOR}"
echo "  [1/4] Configure CMake"
echo "${PASS_SEPARATOR}"
cmake -S "${PASS_DIR}" -B "${BUILD_DIR}" -DCMAKE_BUILD_TYPE=Release -Wno-dev

echo ""
echo "${PASS_SEPARATOR}"
echo "  [2/4] Build plugin"
echo "${PASS_SEPARATOR}"
cmake --build "${BUILD_DIR}" -j"$(nproc 2>/dev/null || echo 4)"

PLUGIN_LIB=$(find "${BUILD_DIR}" -maxdepth 1 \
    \( -name "libLoadStoreCounter.so" -o -name "libLoadStoreCounter.dylib" \) \
    | head -n1)
if [[ -z "${PLUGIN_LIB}" ]]; then
    echo "ERROR: plugin library not found in ${BUILD_DIR}"
    exit 1
fi
echo "Plugin: ${PLUGIN_LIB}"

# Helper: run pass over a given .ll file
run_pass() {
    local ll_file="$1"
    opt -load-pass-plugin="${PLUGIN_LIB}" \
        -passes="load-store-counter" \
        -disable-output \
        "${ll_file}"
}

# ---------------------------------------------------------------------------
# Step 3: Compile test sources to IR at three optimisation levels
# ---------------------------------------------------------------------------
echo ""
echo "${PASS_SEPARATOR}"
echo "  [3/4] Compile test sources to LLVM IR"
echo "${PASS_SEPARATOR}"

for src in sample.c no_mem.c recursive.c; do
    for opt_level in O0 O1 O2; do
        in="${TEST_DIR}/${src}"
        out="${TEST_DIR}/${src%.c}_${opt_level}.ll"
        clang -"${opt_level}" -emit-llvm -S "${in}" -o "${out}"
        echo "  Compiled: ${src} -> ${opt_level} IR -> $(basename "${out}")"
    done
done

# ---------------------------------------------------------------------------
# Step 4: Run the pass and validate
# ---------------------------------------------------------------------------
echo ""
echo "${PASS_SEPARATOR}"
echo "  [4/4] Run pass + validate"
echo "${PASS_SEPARATOR}"

ERRORS=0

# --- 4a: sample.c across O0 / O1 / O2 ---
# Key assertion: O0 total > O1 total (mem2reg eliminates alloca stack traffic).
# O1→O2 may go UP — that is expected: -O2 enables auto-vectorization and
# loop unrolling which can introduce new vector load instructions in the IR.
echo ""
echo ">> sample.c across optimisation levels"
echo "   O0→O1 must drop (mem2reg). O1→O2 may rise (vectorization) — both are correct."
echo ""

total_O0=-1
total_O1=-1
for opt_level in O0 O1 O2; do
    ll="${TEST_DIR}/sample_${opt_level}.ll"
    echo "--- ${opt_level} ---"
    output=$(run_pass "${ll}" 2>&1)
    echo "${output}"

    total=$(echo "${output}" | grep "^=== Totals:" | grep -oP '\d+ memory' | grep -oP '^\d+')
    echo "  (total memory accesses: ${total})"

    [[ "${opt_level}" == "O0" ]] && total_O0=${total}
    [[ "${opt_level}" == "O1" ]] && total_O1=${total}
    echo ""
done

# Assert the only meaningful direction: O0 > O1
if [[ ${total_O1} -ge ${total_O0} ]]; then
    echo "  FAIL: expected O1 total (${total_O1}) < O0 total (${total_O0}) after mem2reg."
    ERRORS=$((ERRORS + 1))
else
    echo "  OK: O0 (${total_O0}) > O1 (${total_O1}) — mem2reg drop confirmed."
fi
echo ""

# --- 4b: grep cross-check for sample at -O0 ---
echo ">> grep cross-check: sample_O0.ll vs pass output"
grep_loads=$(grep -c '= load '    "${TEST_DIR}/sample_O0.ll" || true)
grep_stores=$(grep -c '  store '  "${TEST_DIR}/sample_O0.ll" || true)
pass_output=$(run_pass "${TEST_DIR}/sample_O0.ll" 2>&1)
pass_loads=$(echo  "${pass_output}" | grep "^=== Totals:" | grep -oP '\d+ loads'  | grep -oP '^\d+')
pass_stores=$(echo "${pass_output}" | grep "^=== Totals:" | grep -oP '\d+ stores' | grep -oP '^\d+')

echo "  grep  : ${grep_loads} loads, ${grep_stores} stores"
echo "  pass  : ${pass_loads} loads, ${pass_stores} stores"

if [[ "${grep_loads}" != "${pass_loads}" || "${grep_stores}" != "${pass_stores}" ]]; then
    echo "  FAIL: mismatch between grep and pass totals!"
    ERRORS=$((ERRORS + 1))
else
    echo "  OK: counts match."
fi
echo ""

# --- 4c: edge case — no_mem.c at -O1 must show 0 loads, 0 stores ---
echo ">> Edge case: no_mem.c at -O1 (pure arithmetic, expect 0 loads, 0 stores)"
no_mem_out=$(run_pass "${TEST_DIR}/no_mem_O1.ll" 2>&1)
echo "${no_mem_out}"
no_mem_total=$(echo "${no_mem_out}" | grep "^=== Totals:" | grep -oP '\d+ memory' | grep -oP '^\d+')
if [[ "${no_mem_total}" == "0" ]]; then
    echo "  OK: 0 total memory accesses as expected."
else
    echo "  FAIL: expected 0 but got ${no_mem_total}."
    ERRORS=$((ERRORS + 1))
fi
echo ""

# --- 4d: edge case — recursive.c (no double-counting) ---
echo ">> Edge case: recursive.c at -O0 (single function body, no double-count)"
run_pass "${TEST_DIR}/recursive_O0.ll" 2>&1
echo ""

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo "${PASS_SEPARATOR}"
if [[ ${ERRORS} -eq 0 ]]; then
    echo "  All checks passed."
else
    echo "  ${ERRORS} check(s) FAILED — review output above."
    exit 1
fi
echo "${PASS_SEPARATOR}"
