set(proj python-astro-requirements)

# The Python packages of SlicerAstro (astropy, pyvo, astroquery and their
# dependencies) installed in the Python of the application with pip: they are
# packaged with it, so that the application works offline (the SlicerAstro
# extension installs them at first use in a standard 3D Slicer).
#
# requests (pyvo, astroquery) comes with python-requests-requirements of 3D
# Slicer, built also without the extensions manager.

# Set dependency list
set(${proj}_DEPENDENCIES
  python
  python-pip
  python-setuptools
  python-numpy
  python-requests-requirements
  )

if(NOT DEFINED Slicer_USE_SYSTEM_${proj})
  set(Slicer_USE_SYSTEM_${proj} ${Slicer_USE_SYSTEM_python})
endif()

# Include dependent projects if any
ExternalProject_Include_Dependencies(${proj} PROJECT_VAR proj DEPENDS_VAR ${proj}_DEPENDENCIES)

if(Slicer_USE_SYSTEM_${proj})
  foreach(module_name IN ITEMS astropy pyvo astroquery)
    ExternalProject_FindPythonPackage(
      MODULE_NAME "${module_name}"
      REQUIRED
      )
  endforeach()
endif()

if(NOT Slicer_USE_SYSTEM_${proj})
  set(requirements_file ${CMAKE_BINARY_DIR}/${proj}-requirements.txt)
  configure_file(
    "${CMAKE_CURRENT_LIST_DIR}/Python/python-astro-requirements.txt"
    "${requirements_file}"
    COPYONLY
    )

  ExternalProject_Add(${proj}
    ${${proj}_EP_ARGS}
    DOWNLOAD_COMMAND ""
    SOURCE_DIR ${CMAKE_BINARY_DIR}/${proj}
    BUILD_IN_SOURCE 1
    CONFIGURE_COMMAND ""
    BUILD_COMMAND ""
    INSTALL_COMMAND ${PYTHON_EXECUTABLE} -m pip install --only-binary=:all: --require-hashes -r ${requirements_file}
    LOG_INSTALL 1
    DEPENDS
      ${${proj}_DEPENDENCIES}
    )

  ExternalProject_Add_Step(${proj} requirements
    DEPENDEES build
    DEPENDERS install
    DEPENDS "${requirements_file}"
    )

else()
  ExternalProject_Add_Empty(${proj} DEPENDS ${${proj}_DEPENDENCIES})
endif()
