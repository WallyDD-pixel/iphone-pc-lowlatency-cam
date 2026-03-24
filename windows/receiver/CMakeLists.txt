cmake_minimum_required(VERSION 3.20)
project(low_latency_receiver LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_executable(receiver
  src/main.cpp
)

target_compile_definitions(receiver PRIVATE _CRT_SECURE_NO_WARNINGS NOMINMAX WIN32_LEAN_AND_MEAN)

find_package(PkgConfig REQUIRED)
pkg_check_modules(FFMPEG REQUIRED IMPORTED_TARGET
  libavcodec
  libavformat
  libavutil
  libswscale
)

target_link_libraries(receiver PRIVATE
  ws2_32
  PkgConfig::FFMPEG
)
