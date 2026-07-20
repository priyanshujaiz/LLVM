; RUN: clang -O1 -emit-llvm -S %S/../test/no_mem.c -o %t.ll
; RUN: opt -load-pass-plugin=%S/../build/libLoadStoreCounter.so \
; RUN:     -passes="load-store-counter" -disable-output %t.ll 2>&1 | FileCheck %s

; CHECK: === LoadStoreCounter
; CHECK: Function 'square': 0 loads, 0 stores
; CHECK: Function 'cube':   0 loads, 0 stores
; CHECK: Totals: 0 loads, 0 stores
