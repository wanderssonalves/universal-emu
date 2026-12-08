cmake_minimum_required(VERSION 3.24)
project(UniversalEmuCores LANGUAGES CXX)

if(NOT MSVC OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "Selecione o gerador Visual Studio 17 2022 com -A x64")
endif()

include(ExternalProject)
set(UE_CORES_DIR "${CMAKE_BINARY_DIR}/cores" CACHE PATH "Destino das DLLs libretro")
add_executable(check_core common/check_core.cpp)
target_compile_features(check_core PRIVATE cxx_std_17)
add_subdirectory(ue_wiiu_core)

# Use the Windows artifact from the libretro buildbot or a local build of the port.
function(ue_import_core id upstream)
    set(${id}_DLL "" CACHE FILEPATH "Path to ${upstream}_libretro.dll")
    if(${id}_DLL)
        add_custom_target(${id}_core
            COMMAND check_core "${${id}_DLL}"
            COMMAND "${CMAKE_COMMAND}" -E make_directory "${UE_CORES_DIR}"
            COMMAND "${CMAKE_COMMAND}" -E copy_if_different
                "${${id}_DLL}" "${UE_CORES_DIR}/${id}_libretro.dll"
            DEPENDS check_core VERBATIM)
    endif()
endfunction()

add_subdirectory(ue_vita_core)
add_subdirectory(ue_ps3_core)
add_subdirectory(ue_switch_core)
