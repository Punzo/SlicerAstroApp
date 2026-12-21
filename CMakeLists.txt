cmake_minimum_required(VERSION 3.20.6)

# C++17 (as 3D Slicer)
if(NOT DEFINED CMAKE_CXX_STANDARD)
  set(CMAKE_CXX_STANDARD 17)
endif()
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(EP_GIT_PROTOCOL "https")

#-----------------------------------------------------------------------------
# 3D Slicer sources: the slicerastro-app branch of Punzo/Slicer (upstream main
# with the commits of SlicerAstro: the Markups measurement panel, Slicer PR
# #6662, packaging, VTK from Punzo/VTK; see BUILD.md). For development, a local
# checkout: -Dslicersources_SOURCE_DIR:PATH=/path/to/Slicer
#
# Its VTK is the slicerastro-app branch of Punzo/VTK (slicer/VTK and the OpenXR
# fixes for Linux). VTK takes its version from the release tag found by
# 'git describe': the fork needs the v9.6.x tags (git push <fork> --tags),
# otherwise VTK says 8.0.0 and the build stops at its version check.
include(FetchContent)
if(NOT DEFINED slicersources_SOURCE_DIR)
  # Download Slicer sources and set variables slicersources_SOURCE_DIR and slicersources_BINARY_DIR
  FetchContent_Populate(slicersources
    GIT_REPOSITORY ${EP_GIT_PROTOCOL}://github.com/Punzo/Slicer
    GIT_TAG        13b4036fa771b232b39a1d922e907a392a337ab6 # slicerastro-app
    GIT_PROGRESS   1
    )
else()
  set(slicersources_BINARY_DIR ${CMAKE_CURRENT_BINARY_DIR}/slicersources-subbuild)
endif()

# macOS initialization
set(CMAKE_MODULE_PATH ${slicersources_SOURCE_DIR}/CMake ${CMAKE_MODULE_PATH})
include(SlicerInitializeOSXVariables)

project(SlicerAstroApp)

#-----------------------------------------------------------------------------
# Application
set(Slicer_APPLICATIONS_DIR ${CMAKE_CURRENT_SOURCE_DIR}/Applications)
set(Slicer_MAIN_PROJECT "SlicerAstroApp")

# Organization (folder of the application settings)
set(Slicer_ORGANIZATION_DOMAIN "www.astro.rug.nl")
set(Slicer_ORGANIZATION_NAME   "KapteynAstronomicalInstitute")

# Home module: the AstroWorkbench of SlicerAstro (the application opens on it)
set(Slicer_DEFAULT_HOME_MODULE "AstroWorkbench")
set(Slicer_DEFAULT_FAVORITE_MODULES "AstroWorkbench, AstroVolume, AstroSmoothing, AstroMasking, AstroMomentMaps, AstroProfiles, AstroPVSlice, AstroPVDiagram, AstroModeling, AstroReproject, AstroStatistics")

#-----------------------------------------------------------------------------
# SuperBuild
set(SUPERBUILD_TOPLEVEL_PROJECT Slicer)
set(EXTERNAL_PROJECT_ADDITIONAL_DIR "${CMAKE_CURRENT_SOURCE_DIR}/SuperBuild")
include(ExternalProjectDependency)

# Additional Slicer dependencies looked up in EXTERNAL_PROJECT_ADDITIONAL_DIR:
# the Python packages of SlicerAstro (astropy, pyvo, astroquery, ...) installed
# in the Python of the application, so that they are in its packages (offline)
set(Slicer_ADDITIONAL_DEPENDENCIES
  python-astro-requirements
  )

# Qt modules (Svg is required by 3D Slicer too; SVG icons of the SlicerAstro
# theme)
set(Slicer_ADDITIONAL_REQUIRED_QT_MODULES
  Svg
  )

if(NOT CMAKE_CONFIGURATION_TYPES)
  set(Slicer_DEFAULT_BUILD_TYPE "Release")
endif()
include(SlicerInitializeBuildType)
include(SlicerInitializeReleaseType)

# Date of the version of a Preview release (YYYY-MM-DD; .github/ci/build-app.sh
# takes it from a tag vX.Y.Z-YYYY-MM-DD), instead of the date of the last
# commit. The inner build of 3D Slicer reads it (SlicerVersion.cmake), but
# 3D Slicer does not pass it there.
set(Slicer_MAIN_PROJECT_FORCED_WC_LAST_CHANGED_DATE "" CACHE STRING
  "Date of the application version (YYYY-MM-DD), instead of the date of the last commit")
mark_as_advanced(Slicer_MAIN_PROJECT_FORCED_WC_LAST_CHANGED_DATE)
mark_as_superbuild(Slicer_MAIN_PROJECT_FORCED_WC_LAST_CHANGED_DATE:STRING)

# Application bundle identifier for macOS
if(APPLE)
  set(Slicer_MACOSX_BUNDLE_GUI_IDENTIFIER "nl.rug.astro.slicerastro")
  # hdiutil of the DMG package: the wrapper of the application (longer
  # retries of the detach, Spotlight off, a log), in place of the one of 3D
  # Slicer, which SlicerCPack.cmake sets only when this is not defined
  set(CPACK_COMMAND_HDIUTIL "/bin/sh ${CMAKE_CURRENT_SOURCE_DIR}/Utilities/cpack-hdiutil.sh" CACHE STRING
    "hdiutil command of the CPack DragNDrop generator")
  mark_as_advanced(CPACK_COMMAND_HDIUTIL)
  mark_as_superbuild(CPACK_COMMAND_HDIUTIL:STRING)
endif()

# Installation folder and admin account requirement for Windows
if(WIN32)
  # Note: To avoid escaping issue, make sure to use forward slash when setting
  #       "Slicer_CPACK_NSIS_INSTALL_ROOT". It is replaced by "\\\\" in SlicerCPack.
  set(Slicer_CPACK_NSIS_INSTALL_REQUIRES_ADMIN_ACCOUNT OFF)
  if(Slicer_CPACK_NSIS_INSTALL_REQUIRES_ADMIN_ACCOUNT)
    if(CMAKE_CL_64)
      set(Slicer_CPACK_NSIS_INSTALL_ROOT "$PROGRAMFILES64")
    else()
      set(Slicer_CPACK_NSIS_INSTALL_ROOT "$PROGRAMFILES")
    endif()
  else()
    # No administrative privileges: installed in the folder of the user
    # "C:\Users\<username>\AppData\Local".
    set(Slicer_CPACK_NSIS_INSTALL_ROOT "$LOCALAPPDATA/${Slicer_ORGANIZATION_NAME}")
  endif()
endif()

#-----------------------------------------------------------------------------
# Slicer options: what SlicerAstro uses (the same as its CI builds)
option(BUILD_TESTING                            "Build application test suite"                        ON)
option(Slicer_BUILD_APPLICATIONUPDATE_SUPPORT   "Build application update support"                    OFF)
option(Slicer_BUILD_DOCUMENTATION               "Build documentation (Doxygen, sphinx, ...)"          OFF)
if(WIN32)
  option(Slicer_BUILD_WIN32_CONSOLE_LAUNCHER    "Build ${PROJECT_NAME} launcher executable as a console app on windows (displays console at application start)" OFF)
  option(Slicer_BUILD_WIN32_CONSOLE             "Build application executable as a console app (allows capturing and piping console output)" OFF)
endif()

option(Slicer_BUILD_CLI                         "Build application with CLI modules"                  OFF)
option(Slicer_BUILD_LEGACY_CLI                  "Build application with legacy CLI modules"           OFF)
option(Slicer_BUILD_DICOM_SUPPORT               "Build application with DICOM support"                OFF)
option(Slicer_BUILD_DIFFUSION_SUPPORT           "Build application with Diffusion support"            OFF)
option(Slicer_BUILD_EXTENSIONMANAGER_SUPPORT    "Build application with ExtensionManager support"     OFF)
# ON: the music of AstroVR (QSoundEffect) and the Qt Multimedia wrapping of PythonQt
option(Slicer_BUILD_MULTIMEDIA_SUPPORT          "Build application with Qt Multimedia support"        ON)
option(Slicer_BUILD_MULTIVOLUME_SUPPORT         "Build application with MultiVolume support"          OFF)
option(Slicer_BUILD_PARAMETERSERIALIZER_SUPPORT "Build application with parameter serializer support" OFF)
# ON: the Python modules load their .ui files with the designer plugins of the
# CTK and Slicer widgets (without them ctkCollapsibleButton is a plain QWidget)
option(Slicer_BUILD_QT_DESIGNER_PLUGINS         "Build Qt designer plugins"                           ON)
option(Slicer_BUILD_USAGE_LOGGING_SUPPORT       "Build application with usage logging support"        OFF)
option(Slicer_BUILD_WEBENGINE_SUPPORT           "Build application with Qt WebEngine support"         OFF)
option(Slicer_USE_PYTHONQT                      "Build application with Python support"               ON)
option(Slicer_USE_QtTesting                     "Build application with QtTesting support"            OFF)
option(Slicer_USE_SimpleITK                     "Build application with SimpleITK support"            OFF)

option(Slicer_BUILD_BRAINSTOOLS                 "Build application with BRAINSTools module"           OFF)
option(Slicer_BUILD_DataStore                   "Build application with DataStore module"             OFF)
option(Slicer_BUILD_CompareVolumes              "Build application with CompareVolumes module"        OFF)
option(Slicer_BUILD_LandmarkRegistration        "Build application with LandmarkRegistration module"  OFF)
option(Slicer_BUILD_SurfaceToolbox              "Build application with SurfaceToolbox module"        OFF)

# Enable Slicer built-in modules
set(Slicer_CLIMODULES_ENABLED
  )
set(Slicer_QTLOADABLEMODULES_ENABLED
  )
set(Slicer_QTSCRIPTEDMODULES_ENABLED
  )

# Disable Slicer built-in modules: medical content, modules SlicerAstro
# replaces (SlicerAstroWelcome replaces the Welcome module), and CropVolume
# (it needs the ResampleScalarVectorDWIVolume CLI; the CLI modules are not built)
set(Slicer_CLIMODULES_DISABLED
  )
set(Slicer_QTLOADABLEMODULES_DISABLED
  CropVolume
  SceneViews
  SlicerWelcome
  )
set(Slicer_QTSCRIPTEDMODULES_DISABLED
  CropVolumeSequence
  DMRIInstall
  Endoscopy
  LabelStatistics
  PerformanceTests
  VectorToScalarVolume
  )

#-----------------------------------------------------------------------------
# Bundled extensions: SlicerVirtualReality (immersive view; the UI to start it
# comes later), then SlicerAstro. Each one is fetched at a pinned commit, or
# taken from a local checkout: -D<name>_SOURCE_DIR:PATH=/path/to/<name>
set(SlicerAstro_BUILD_TESTING ${BUILD_TESTING})
mark_as_superbuild(SlicerAstro_BUILD_TESTING:BOOL)
# the time limit of a test of SlicerAstro (seconds): longer where the tests
# render much slower (the CI: the software OpenGL of the macOS runners)
set(SlicerAstro_TEST_TIMEOUT 900 CACHE STRING "Time limit of a test of SlicerAstro (seconds)")
mark_as_superbuild(SlicerAstro_TEST_TIMEOUT:STRING)

macro(slicerastroapp_add_extension name repository tag)
  if(NOT DEFINED ${name}_SOURCE_DIR)
    set(${name}_SOURCE_DIR "${CMAKE_BINARY_DIR}/${name}")
    FetchContent_Populate(${name}
      SOURCE_DIR     ${${name}_SOURCE_DIR}
      GIT_REPOSITORY ${EP_GIT_PROTOCOL}://github.com/${repository}.git
      GIT_TAG        ${tag}
      GIT_PROGRESS   1
      QUIET
      )
  endif()
  message(STATUS "Remote - ${name} [${${name}_SOURCE_DIR}]")
  list(APPEND Slicer_EXTENSION_SOURCE_DIRS ${${name}_SOURCE_DIR})
endmacro()

if(NOT APPLE)
  # (no virtual reality on macOS: neither OpenVR nor OpenXR)
  # Punzo/SlicerVirtualReality slicerastro-app: upstream c9179ed with the
  # bindings of bare hands (XR_EXT_hand_interaction), until upstream has them
  slicerastroapp_add_extension(SlicerVirtualReality
    Punzo/SlicerVirtualReality 45936b8ed8a06e03099b1837eb8e9538fad813f7)
  # the VTK modules of virtual reality are built in the VTK of 3D Slicer
  # (SlicerVirtualReality bundled in an application)
  set(SlicerVirtualReality_HAS_OPENVR_SUPPORT ON)
  set(SlicerVirtualReality_HAS_OPENXR_SUPPORT ON)
  # no OpenXR remoting (streaming to HoloLens): bundled, SlicerVirtualReality
  # enables the VTK module without its SDK (VTK configure failed on Windows:
  # OpenXRRemoting not found)
  set(SlicerVirtualReality_HAS_OPENXRREMOTING_SUPPORT OFF)
  foreach(varname IN ITEMS OPENVR OPENXR OPENXRREMOTING)
    mark_as_superbuild(SlicerVirtualReality_HAS_${varname}_SUPPORT:BOOL)
  endforeach()
  include(${SlicerVirtualReality_SOURCE_DIR}/SuperBuildPrerequisites.cmake)
  # VTK depends on both SDKs (SuperBuildPrerequisites.cmake calls
  # ExternalProject_Add_Dependencies once per SDK, and each call replaces the
  # previous one: VTK would not depend on OpenVR)
  ExternalProject_Add_Dependencies(VTK DEPENDS OpenVR OpenXR-SDK)
  # the SDKs for the VTK modules of virtual reality (OpenVR and OpenXR-SDK
  # pass them only to the inner build of 3D Slicer)
  mark_as_superbuild(
    VARS
      OpenVR_INCLUDE_DIR:PATH
      OpenVR_LIBRARY:FILEPATH
      OpenXR_DIR:PATH
    PROJECTS
      VTK
    )
  # the modules of SlicerVirtualReality look for the packages vtkRenderingVR,
  # vtkRenderingOpenVR and vtkRenderingOpenXR, and its packaging installs them
  # and vtkRenderingVRModels as projects (separate builds of its standalone
  # superbuild); bundled, they are modules of the VTK of 3D Slicer: a small
  # build tree with package configurations that use the VTK targets
  # (VTK::RenderingVR, ...), and nothing to install (installed with VTK)
  set(modules RenderingVR RenderingOpenVR RenderingOpenXR RenderingVRModels)
  set(configs_dir ${CMAKE_BINARY_DIR}/SlicerVirtualReality-vtk-configs)
  function(slicerastroapp_configure_vtk_configs binary_dir)
    set(args -G ${CMAKE_GENERATOR})
    if(CMAKE_GENERATOR_PLATFORM)
      list(APPEND args -A ${CMAKE_GENERATOR_PLATFORM})
    endif()
    if(CMAKE_MAKE_PROGRAM)
      list(APPEND args -DCMAKE_MAKE_PROGRAM:FILEPATH=${CMAKE_MAKE_PROGRAM})
    endif()
    execute_process(
      COMMAND ${CMAKE_COMMAND} ${args} ${ARGN}
        -S ${CMAKE_CURRENT_SOURCE_DIR}/SuperBuild/SlicerVirtualReality-vtk-configs -B ${binary_dir}
      RESULT_VARIABLE result
      OUTPUT_QUIET
      )
    if(NOT result EQUAL 0)
      message(FATAL_ERROR "Configuring ${binary_dir} failed: ${result}")
    endif()
  endfunction()
  # (comma-separated: a list argument would be split by the function)
  list(JOIN modules "," modules_argument)
  slicerastroapp_configure_vtk_configs(${configs_dir} "-DMODULES:STRING=${modules_argument}")
  # SlicerVirtualReality packages one more project, a cmake_install.cmake it
  # writes in the inner build of 3D Slicer (the OpenXR action files of VTK
  # removed from the package), with no build tree for the preinstall step of
  # CPack: the same small build tree there, configured once (its
  # cmake_install.cmake is then the one of SlicerVirtualReality)
  set(cleanup_dir ${CMAKE_BINARY_DIR}/Slicer-build/vtkRenderingOpenXR-manifest-cleanup)
  if(NOT EXISTS ${cleanup_dir}/CMakeCache.txt)
    slicerastroapp_configure_vtk_configs(${cleanup_dir})
  endif()
  foreach(module IN LISTS modules)
    set(vtk${module}_DIR ${configs_dir})
    mark_as_superbuild(VARS vtk${module}_DIR:PATH)
  endforeach()
endif()
slicerastroapp_add_extension(SlicerAstro
  Punzo/SlicerAstro fc0e7e0b513a7f9ea40b0477edd1d6323dd2935b) # main

#-----------------------------------------------------------------------------
# Add Slicer sources
add_subdirectory(${slicersources_SOURCE_DIR} ${slicersources_BINARY_DIR})
