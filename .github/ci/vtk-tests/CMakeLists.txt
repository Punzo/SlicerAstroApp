# The tests that Punzo/VTK adds to VTK (rendering of volumes larger than the
# memory of the graphics card, scalar range in parallel), built against the VTK
# of the application: 3D Slicer builds VTK without its tests. Run by
# test-app.sh.
#
#   cmake -S . -B <build dir> -DVTK_DIR=<build>/VTK-build -DVTK_SOURCE_DIR=<build>/VTK
cmake_minimum_required(VERSION 3.16.3)
project(SlicerAstroAppVTKTests CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release)
endif()

# the packages VTK was built with (TBB)
load_cache("${VTK_DIR}" READ_WITH_PREFIX VTK_CACHE_ TBB_DIR)
if(VTK_CACHE_TBB_DIR AND NOT TBB_DIR)
  set(TBB_DIR "${VTK_CACHE_TBB_DIR}" CACHE PATH "TBB of VTK")
endif()
find_package(VTK REQUIRED COMPONENTS
  CommonCore CommonDataModel CommonMath CommonSystem FiltersSources glad
  InteractionStyle RenderingCore RenderingOpenGL2 RenderingVolume RenderingVolumeOpenGL2)
if(NOT VTK_SOURCE_DIR)
  message(FATAL_ERROR "VTK_SOURCE_DIR is not set")
endif()

enable_testing()
foreach(test IN ITEMS
    Common/DataModel/Testing/Cxx/TestImageDataScalarRange
    Rendering/VolumeOpenGL2/Testing/Cxx/TestVolumeBrickPyramid
    Rendering/VolumeOpenGL2/Testing/Cxx/TestGPURayCastCroppingPosition
    Rendering/VolumeOpenGL2/Testing/Cxx/TestGPURayCastOutOfCore)
  get_filename_component(name ${test} NAME)
  # the main() of the test: int <name>(int, char*[])
  set(main "${CMAKE_CURRENT_BINARY_DIR}/${name}Main.cxx")
  file(WRITE "${main}.in" "int ${name}(int, char*[]);\nint main(int argc, char* argv[])\n{\n  return ${name}(argc, argv);\n}\n")
  configure_file("${main}.in" "${main}" COPYONLY)
  add_executable(${name} "${main}" "${VTK_SOURCE_DIR}/${test}.cxx")
  target_link_libraries(${name} PRIVATE ${VTK_LIBRARIES})
  # vtkTestErrorObserver.h: a header of VTK::TestingCore, not built
  target_include_directories(${name} PRIVATE "${VTK_SOURCE_DIR}/Testing/Core")
  vtk_module_autoinit(TARGETS ${name} MODULES ${VTK_LIBRARIES})
  # LAUNCHER: the launcher of the application, with the paths of the libraries
  # of its build tree
  add_test(NAME ${name} COMMAND ${LAUNCHER} $<TARGET_FILE:${name}>)
  # as VTK (VTK_SKIP_RETURN_CODE): a test that cannot run on this computer
  set_tests_properties(${name} PROPERTIES SKIP_RETURN_CODE 125)
endforeach()
