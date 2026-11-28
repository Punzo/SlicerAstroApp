# OpenVR of SlicerVirtualReality (found first in this directory: see
# EXTERNAL_PROJECT_ADDITIONAL_DIR), with a SONAME on Linux.
#
# The libopenvr_api.so of OpenVR has no SONAME: the libraries and programs
# linked with it (vtkRenderingOpenVR, the application) would load it by the
# absolute path of the build tree, which does not exist on the computers of
# the users ("error while loading shared libraries:
# .../OpenVR/bin/linux64/libopenvr_api.so"). With the SONAME they load
# "libopenvr_api.so", the one of the package.

include(${SlicerVirtualReality_SOURCE_DIR}/SuperBuild/External_OpenVR.cmake)

if(UNIX AND NOT APPLE AND TARGET OpenVR AND OpenVR_LIBRARY MATCHES "/bin/linux64/libopenvr_api.so$")
  find_program(PATCHELF_EXECUTABLE patchelf)
  if(NOT PATCHELF_EXECUTABLE)
    message(FATAL_ERROR "patchelf is required to build the virtual reality support on Linux "
                        "(e.g. sudo apt install patchelf)")
  endif()
  ExternalProject_Add_Step(OpenVR soname
    COMMAND ${PATCHELF_EXECUTABLE} --set-soname libopenvr_api.so ${OpenVR_LIBRARY}
    COMMENT "Setting the SONAME of ${OpenVR_LIBRARY}"
    DEPENDEES download
    DEPENDERS install
    )
endif()
