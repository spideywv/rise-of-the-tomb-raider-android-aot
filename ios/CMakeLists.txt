cmake_minimum_required(VERSION 3.25)
project(rottr_ios LANGUAGES C CXX OBJCXX)

set(ROOT "${CMAKE_CURRENT_SOURCE_DIR}/..")
set(SDL_SOURCE "${ROOT}/third_party/SDL3-3.2.12" CACHE PATH "Pinned SDL3 source")
set(ROTTR_JIT_LIB "${ROOT}/jit/target/aarch64-apple-ios/release/librottrjit.a"
    CACHE FILEPATH "AArch64 Apple iOS AOT static library")

if(NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
  message(FATAL_ERROR "Configure this target with an Apple iOS toolchain")
endif()

if(NOT EXISTS "${SDL_SOURCE}/CMakeLists.txt")
  message(FATAL_ERROR "missing SDL3 source at ${SDL_SOURCE}; run tools/fetch_deps.sh")
endif()
if(NOT EXISTS "${ROTTR_JIT_LIB}")
  message(FATAL_ERROR "missing ${ROTTR_JIT_LIB}; run tools/build_ios.sh")
endif()

set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)
set(SDL_TESTS OFF CACHE BOOL "" FORCE)
set(SDL_EXAMPLES OFF CACHE BOOL "" FORCE)
add_subdirectory("${SDL_SOURCE}" sdl3)

file(GLOB RT_SOURCES CONFIGURE_DEPENDS "${ROOT}/runtime/src/*.c")

add_library(rottr_ios_runtime OBJECT
  ${CMAKE_CURRENT_SOURCE_DIR}/native/ios_main.mm
  ${RT_SOURCES}
  ${ROOT}/runtime/include/eh64.c
)

target_include_directories(rottr_ios_runtime PRIVATE
  "${ROOT}/runtime/include"
  "${ROOT}/runtime/src"
)
target_compile_definitions(rottr_ios_runtime PRIVATE
  W64_LAZY_JIT=1
  NOMINMAX
)
target_compile_options(rottr_ios_runtime PRIVATE
  $<$<COMPILE_LANGUAGE:C>:-O2 -g -fwrapv -fno-strict-aliasing -ffp-contract=off -fsigned-char -Wno-unused-function>
  $<$<COMPILE_LANGUAGE:CXX>:-O2 -std=c++17 -w>
  $<$<COMPILE_LANGUAGE:OBJCXX>:-O2 -x objective-c++>
)

add_executable(RiseOfTheTombRaider MACOSX_BUNDLE
  $<TARGET_OBJECTS:rottr_ios_runtime>
)
target_link_libraries(RiseOfTheTombRaider PRIVATE
  SDL3::SDL3-static
  "${ROTTR_JIT_LIB}"
  "-framework Foundation"
  "-framework UIKit"
)

set_target_properties(RiseOfTheTombRaider PROPERTIES
  BUNDLE True
  MACOSX_BUNDLE_GUI_IDENTIFIER "com.rottr.ios"
  MACOSX_BUNDLE_BUNDLE_NAME "Rise of the Tomb Raider"
  MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/native/Info.plist.in"
  XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1,2"
  XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET "15.0"
  XCODE_ATTRIBUTE_ARCHS "arm64"
  XCODE_ATTRIBUTE_ONLY_ACTIVE_ARCH "NO"
  XCODE_ATTRIBUTE_ENABLE_BITCODE "NO"
  LINKER_LANGUAGE OBJCXX
)
