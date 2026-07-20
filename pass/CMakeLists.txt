cmake_minimum_required(VERSION 3.13.4)
project(LoadStoreCounterPass)

find_package(LLVM REQUIRED CONFIG)

message(STATUS "Found LLVM ${LLVM_PACKAGE_VERSION}")
message(STATUS "Using LLVMConfig.cmake in: ${LLVM_DIR}")

list(APPEND CMAKE_MODULE_PATH ${LLVM_CMAKE_DIR})
include(AddLLVM)

add_definitions(${LLVM_DEFINITIONS})
include_directories(${LLVM_INCLUDE_DIRS})

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Build as a shared library so it can be loaded with `opt -load-pass-plugin`
add_library(LoadStoreCounter MODULE
  LoadStoreCounter.cpp
)

# Allow undefined symbols in shared libs on macOS (resolved at opt load time)
target_link_libraries(LoadStoreCounter
  "$<$<PLATFORM_ID:Darwin>:-undefined dynamic_lookup>"
)
