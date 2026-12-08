# O porte acompanha cemu-project/Cemu e já fornece a camada de vídeo, áudio e input.
set(UE_CEMU_SOURCE "" CACHE PATH "Checkout local de cemu-libretro com submódulos")
set(UE_CEMU_REVISION "290dd22993e5c0fac82346c05b8a8392aacac960" CACHE STRING "Commit ou ramo do porte libretro")
if(UE_CEMU_SOURCE)
    set(source_args SOURCE_DIR "${UE_CEMU_SOURCE}" DOWNLOAD_COMMAND "")
else()
    set(source_args
        GIT_REPOSITORY https://github.com/WizzardSK/cemu-libretro.git
        GIT_TAG "${UE_CEMU_REVISION}"
        GIT_SUBMODULES_RECURSE TRUE)
endif()

ExternalProject_Add(ue_wiiu_core
    ${source_args}
    DEPENDS check_core
    UPDATE_DISCONNECTED TRUE
    CMAKE_ARGS
        -DENABLE_LIBRETRO=ON -DENABLE_WXWIDGETS=OFF
        -DENABLE_DISCORD_RPC=OFF -DENABLE_CUBEB=OFF
        -DVCPKG_TARGET_TRIPLET=x64-windows-static
        "-DCMAKE_PROJECT_INCLUDE:FILEPATH=${CMAKE_CURRENT_SOURCE_DIR}/output.cmake"
        "-DUE_OUTPUT:PATH=<BINARY_DIR>/ue-output"
    BUILD_COMMAND "${CMAKE_COMMAND}" --build <BINARY_DIR> --config Release --target cemu_libretro
    INSTALL_COMMAND "$<TARGET_FILE:check_core>" "<BINARY_DIR>/ue-output/cemu_libretro.dll"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${UE_CORES_DIR}"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different
            "<BINARY_DIR>/ue-output/cemu_libretro.dll" "${UE_CORES_DIR}/ue_wiiu_libretro.dll"
    BUILD_ALWAYS TRUE
)
