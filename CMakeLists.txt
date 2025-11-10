cmake_minimum_required(VERSION 3.14)

project(bmc_datasync)
set(TARGET_LIB ${PROJECT_NAME})
set(BUILD_DIR temp)

if (EXISTS "${CMAKE_BINARY_DIR}/conanbuildinfo.cmake")
    include(${CMAKE_BINARY_DIR}/conanbuildinfo.cmake)
    conan_basic_setup()
endif()

set(APP_INSTALL_DIR opt/bmc/apps/${PROJECT_NAME})
set(LUACLIB_INSTALL_DIR ${APP_INSTALL_DIR}/luaclib)

add_subdirectory("src/lualib-src")

if(BUILD_MANUFACTURE)
    install(DIRECTORY manufacture/ DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
endif()

if(NOT ${CMAKE_BUILD_TYPE} STREQUAL Release)
    install(DIRECTORY gen/debug/ DESTINATION ${APP_INSTALL_DIR}/debug OPTIONAL)
    install(DIRECTORY src/debug/lualib DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
endif()

install(DIRECTORY src/lualib DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
install(DIRECTORY include/ DESTINATION opt/bmc/lualib OPTIONAL)
install(DIRECTORY src/service DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
install(DIRECTORY gen/${PROJECT_NAME}/ DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
install(DIRECTORY gen/class DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
install(FILES mds/schema.json DESTINATION ${APP_INSTALL_DIR}/mds OPTIONAL)
install(FILES mds/service.json DESTINATION ${APP_INSTALL_DIR}/mds OPTIONAL)
install(DIRECTORY dist/user_conf/rootfs/ DESTINATION . USE_SOURCE_PERMISSIONS OPTIONAL)
install(FILES dist/config.cfg DESTINATION ${APP_INSTALL_DIR} OPTIONAL)
