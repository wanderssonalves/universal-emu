# Só altera o destino do core, sem mudar o checkout nem os projetos do vcpkg.
if(CMAKE_CURRENT_SOURCE_DIR STREQUAL CMAKE_SOURCE_DIR AND DEFINED UE_OUTPUT)
    function(ue_set_core_output)
        if(NOT TARGET cemu_libretro)
            message(FATAL_ERROR "O checkout precisa fornecer o target cemu_libretro")
        endif()
        set_target_properties(cemu_libretro PROPERTIES
            PREFIX "" OUTPUT_NAME "cemu_libretro"
            RUNTIME_OUTPUT_DIRECTORY_RELEASE "${UE_OUTPUT}"
            LIBRARY_OUTPUT_DIRECTORY_RELEASE "${UE_OUTPUT}")
    endfunction()
    cmake_language(DEFER CALL ue_set_core_output)
endif()
