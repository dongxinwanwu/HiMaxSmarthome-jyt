cmake_minimum_required(VERSION 3.25)
project(smarthome)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 17)
#set(CMAKE_C_EXTENSIONS OFF)

#set(CMAKE_VERBOSE_MAKEFILE ON)
#set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

#message(STATUS "目标系统名称: ${CMAKE_SYSTEM_NAME}")
#message(STATUS "目标系统版本: ${CMAKE_SYSTEM_VERSION}")
#message(STATUS "目标系统处理器: ${CMAKE_SYSTEM_PROCESSOR}")
#message(STATUS "CMAKE_C_COMPILER_ID: ${CMAKE_C_COMPILER_ID}")
#if (CMAKE_C_COMPILER_ID MATCHES "Clang")
#    message(STATUS "Using Clang")
#elseif (CMAKE_C_COMPILER_ID MATCHES "GNU")
#    message(STATUS "Using GCC")
#else ()
#    message(SEND_ERROR "Unsupported compiler")
#endif ()


#set(CMAKE_MODULE_PATH ${CMAKE_CURRENT_SOURCE_DIR}/cmake/)
set(LINK_SCRIPT ${CMAKE_CURRENT_SOURCE_DIR}/link/script.lds)

include(cmake/version.cmake)

# -pedantic   ansi c
ADD_COMPILE_OPTIONS(
        -W -Wall -Wextra -Wshadow -Wformat -Wpointer-arith -Wwrite-strings
        -D__WUR= -D_REENTRANT
        -D_FILE_OFFSET_BITS=64
        -DTIXML_USE_STLls
        -fstack-protector-all
        -Wstack-protector
        -funwind-tables
        -ffunction-sections
        -fdata-sections
        -fasynchronous-unwind-tables
        -fexceptions
)

ADD_LINK_OPTIONS(
        -Wl,--export-dynamic
        -Wl,--gc-sections
)

if (DEFINED YOCTO_RELEASE)
    message(STATUS "YOCTO BSP Release")
    set(CMAKE_INSTALL_PREFIX "/opt/smarthome")
else ()
    if (COVERAGE)
        message(STATUS "Coverage mode")
        SET(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -fprofile-arcs -ftest-coverage")
        SET(CMAKE_LINKER_FLAGS "${CMAKE_LINKER_FLAGS} -lgcov")
    endif ()
    set(CMAKE_INSTALL_PREFIX ${CMAKE_CURRENT_SOURCE_DIR}/install/${PROJECT_NAME})

    # package
    set(CPACK_GENERATOR " tar.gz ")
    set(CPACK_SET_DESTDIR ON)
    set(CPACK_PACKAGE_NAME ${PROJECT_NAME})
endif ()

if (CMAKE_BUILD_TYPE MATCHES "Debug")
    message(STATUS "Debug mode")
    ADD_COMPILE_OPTIONS(-g -O0 -no-pie)
    option(ASAN "Enable AddressSanitizer (ASan)" OFF)
    option(TSAN "Enable ThreadSanitizer (TSan)" OFF)
    option(COVERAGE "Enable gcov" OFF)
    add_compile_definitions(
            ENABLE_MTRACE=1
    )
else ()
    message(STATUS "Release mode")
    set(CMAKE_STRIP true)
    set(CMAKE_INSTALL_DO_STRIP ON)
    ADD_COMPILE_OPTIONS(-O3 -DNDEBUG -fomit-frame-pointer -ffunction-sections -fdata-sections)
    option(ASAN "Enable AddressSanitizer (ASan)" OFF)
    option(TSAN "Enable ThreadSanitizer (TSan)" OFF)
    add_compile_definitions(
            ENABLE_MTRACE=0
    )
endif ()

if ((ASAN OR TSAN) AND NOT (CMAKE_C_COMPILER_ID MATCHES "AppleClang|GNU|Clang"))
    message(SEND_ERROR "Sanitizer support requires clang or gcc. Try again with -DCMAKE_C_COMPILER.")
endif ()

if (ASAN)
    message(STATUS "Enabling AddressSanitizer (ASan)")
    add_definitions(-D__ASAN__=1)
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS}\
        -static-libasan\
        -static-libubsan\
        -fno-omit-frame-pointer\
        -fno-optimize-sibling-calls\
        -fsanitize=address\
        -fsanitize=null\
        -fsanitize=return\
        -fsanitize=bool\
        -fsanitize=enum\
        -fsanitize=leak\
        -fsanitize=undefined")
    set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -fno-omit-frame-pointer -fsanitize=address")
    set(CMAKE_STATIC_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -fno-omit-frame-pointer -fsanitize=address")
    set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -fno-omit-frame-pointer -fsanitize=address")
endif ()

if (TSAN)
    message(STATUS "Enabling ThreadSanitizer (TSan)")
    add_definitions(-D__TSAN__=1)
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -fno-omit-frame-pointer -fsanitize=thread -pie -fPIE")
    set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -fno-omit-frame-pointer -fsanitize=thread")
    set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -fno-omit-frame-pointer -fsanitize=thread")
endif ()

list(LENGTH CMAKE_C_IMPLICIT_INCLUDE_DIRECTORIES list_length)
math(EXPR last_index "${last_length} - 1")
list(GET CMAKE_C_IMPLICIT_INCLUDE_DIRECTORIES ${last_index} LAST_ELEMENT)
# message(STATUS ${LAST_ELEMENT})

include_directories(
        lib/include
        lib/include/tuya
        ${LAST_ELEMENT}/libxml2
)

link_directories(
        ${CMAKE_SOURCE_DIR}/lib/lib/tuya
)
if (ASAN OR TSAN)
    link_directories(lib/lib/libasan)
endif ()

#set TRIAL_MODE=1 to use default TUYA id in main.c
#add_compile_definitions(TRIAL_MODE=1)

FILE(GLOB_RECURSE SourceList SOURCES source/*.c)
add_executable(${PROJECT_NAME} ${SourceList})
set_target_properties(${PROJECT_NAME} PROPERTIES LINK_DEPENDS ${LINK_SCRIPT})

generate_version_header(
        ${PROJECT_NAME}
        ${CMAKE_CURRENT_SOURCE_DIR}/source/version.h.in
        ${CMAKE_CURRENT_BINARY_DIR}/generated
)

#add_executable(upgrade source/upgrade/upgrade.cpp ${UpdateSourceList})
#target_link_libraries(upgrade -lcjson -lcurl)
add_subdirectory(${CMAKE_SOURCE_DIR}/plugin)
add_subdirectory(${CMAKE_SOURCE_DIR}/sub)

if (ASAN)
    target_link_libraries(${PROJECT_NAME} dl pthread tuya_gw_ext_sdk m ev xml2 eibclient zlog asan ubsan stdc++)
elseif (TSAN)
    target_link_libraries(${PROJECT_NAME} dl pthread tuya_gw_ext_sdk m ev xml2 eibclient zlog tsan stdc++)
else ()
    target_link_libraries(${PROJECT_NAME} dl pthread tuya_gw_ext_sdk m ev xml2 eibclient zlog)
endif ()

set(PLUGINS "")
file(GLOB_RECURSE files RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}/plugin/compile" "${CMAKE_SOURCE_DIR}/plugin/compile/*.c")
foreach (file ${files})
    string(REGEX REPLACE "\\.c" "" name ${file})
    list(APPEND PLUGINS ${name})
endforeach ()

# install
set(CONFIGS ${CMAKE_CURRENT_SOURCE_DIR}/config/ObjectModel.xml ${CMAKE_CURRENT_SOURCE_DIR}/config/zlog.conf)
set(SCRIPTS
        ${CMAKE_CURRENT_SOURCE_DIR}/script/log.sh
        ${CMAKE_CURRENT_SOURCE_DIR}/script/public.sh
        ${CMAKE_CURRENT_SOURCE_DIR}/script/pvt.sh
)

install(TARGETS ${PROJECT_NAME} ${PLUGINS}
        PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE
        RUNTIME DESTINATION ${CMAKE_INSTALL_PREFIX}/bin
        LIBRARY DESTINATION ${CMAKE_INSTALL_PREFIX}/plugin
        ARCHIVE DESTINATION ${CMAKE_INSTALL_PREFIX}/plugin
)

install(FILES ${CONFIGS} DESTINATION ${CMAKE_INSTALL_PREFIX}/config)
install(PROGRAMS ${SCRIPTS} DESTINATION ${CMAKE_INSTALL_PREFIX}/script)
install(DIRECTORY DESTINATION ${CMAKE_INSTALL_PREFIX}/upgrade)
install(DIRECTORY DESTINATION ${CMAKE_INSTALL_PREFIX}/tmp)
install(DIRECTORY DESTINATION ${CMAKE_INSTALL_PREFIX}/backup)
install(DIRECTORY DESTINATION ${CMAKE_INSTALL_PREFIX}/log)
install(DIRECTORY DESTINATION ${CMAKE_INSTALL_PREFIX}/plugin)
install(SCRIPT ${CMAKE_CURRENT_SOURCE_DIR}/cmake/install.cmake)
#install(CODE "MESSAGE(\"install complete\")")
