project(SlicerAstroApp)

include(SlicerMacroBuildApplication)

# --------------------------------------------------------------------------
# Properties
# --------------------------------------------------------------------------
SlicerReadApplicationProperties()

# --------------------------------------------------------------------------
# Folder
# --------------------------------------------------------------------------
set(${PROJECT_NAME}_FOLDER "App-${PROJECT_NAME}")

# --------------------------------------------------------------------------
# Resources: the fonts of the splash screen are the ones of the SlicerAstro
# theme, in the sources of the bundled extension
# --------------------------------------------------------------------------
set(SlicerAstroApp_RESOURCES_DIR ${CMAKE_CURRENT_SOURCE_DIR}/Resources)
set(SlicerAstroApp_FONTS_DIR)
foreach(extension_source_dir IN LISTS Slicer_EXTENSION_SOURCE_DIRS)
  get_filename_component(extension_name ${extension_source_dir} NAME)
  if(extension_name STREQUAL "SlicerAstro")
    set(SlicerAstroApp_FONTS_DIR ${extension_source_dir}/AstroVolume/Widgets/Resources/Fonts)
  endif()
endforeach()
if(NOT EXISTS "${SlicerAstroApp_FONTS_DIR}/AtkinsonHyperlegibleNext-Regular.ttf")
  message(FATAL_ERROR "SlicerAstroApp: fonts of the SlicerAstro theme not found [${SlicerAstroApp_FONTS_DIR}]"
                      " (the SlicerAstro extension must be in Slicer_EXTENSION_SOURCE_DIRS)")
endif()
configure_file(Resources/App.qrc.in ${CMAKE_CURRENT_BINARY_DIR}/App.qrc @ONLY)

# --------------------------------------------------------------------------
# Application library
# --------------------------------------------------------------------------
set(APPLIB_NAME "q${PROJECT_NAME}")

set(APPLIB_SRCS
  qSlicerAstroAppMainWindow.cxx
  qSlicerAstroAppMainWindow.h
  qSlicerAstroAppMainWindow_p.h
  qSlicerAstroAppSplashScreen.cxx
  qSlicerAstroAppSplashScreen.h
  Widgets/qAppStyle.cxx
  Widgets/qAppStyle.h
  )

set(APPLIB_MOC_SRCS
  qSlicerAstroAppMainWindow.h
  qSlicerAstroAppSplashScreen.h
  Widgets/qAppStyle.h
  )

set(APPLIB_UI_SRCS
  )

set(APPLIB_RESOURCES
  ${CMAKE_CURRENT_BINARY_DIR}/App.qrc
  )

slicerMacroBuildAppLibrary(
  NAME ${APPLIB_NAME}
  DESCRIPTION_SUMMARY ${${PROJECT_NAME}_DESCRIPTION_SUMMARY}
  DESCRIPTION_FILE ${${PROJECT_NAME}_DESCRIPTION_FILE}
  APPLICATION_NAME ${${PROJECT_NAME}_APPLICATION_NAME}
  EXPORT_DIRECTIVE "Q_SLICERASTRO_APP_EXPORT"
  FOLDER ${${PROJECT_NAME}_FOLDER}
  SRCS ${APPLIB_SRCS}
  MOC_SRCS ${APPLIB_MOC_SRCS}
  UI_SRCS ${APPLIB_UI_SRCS}
  RESOURCES ${APPLIB_RESOURCES}
  )

# --------------------------------------------------------------------------
# Application executable
# --------------------------------------------------------------------------

# Configure launcher only for the main application
set(extra_args)
if(${PROJECT_NAME} STREQUAL ${Slicer_MAIN_PROJECT})
  set(extra_args CONFIGURE_LAUNCHER)
endif()

set(APP_SRCS
  Main.cxx
  )

set(APP_TARGET_LIBRARIES ${APPLIB_NAME})

slicerMacroBuildApplication(
  NAME ${PROJECT_NAME}
  APPLICATION_NAME ${${PROJECT_NAME}_APPLICATION_NAME}
  # The application shows its own splash screen (qSlicerAstroAppSplashScreen).
  # The one of the launcher stayed over the main window for 3 minutes when the
  # application wrote a message in its first second: the launcher then hides
  # its splash screen while Qt is still showing it.
  LAUNCHER_SPLASHSCREEN_ENABLED OFF
  APPLE_ICON_FILE ${${PROJECT_NAME}_APPLE_ICON_FILE}
  WIN_ICON_FILE ${${PROJECT_NAME}_WIN_ICON_FILE}
  LINUX_ICON_FILE ${${PROJECT_NAME}_LINUX_ICON_FILE}
  LICENSE_FILE ${${PROJECT_NAME}_LICENSE_FILE}
  FOLDER ${${PROJECT_NAME}_FOLDER}
  SRCS ${APP_SRCS}
  TARGET_LIBRARIES ${APP_TARGET_LIBRARIES}
  TARGET_NAME_VAR "APP_TARGET_NAME"
  DEFAULT_SETTINGS_FILE Resources/Settings/DefaultSettings.ini
  ${extra_args}
  )

# --------------------------------------------------------------------------
# Python packages
# --------------------------------------------------------------------------

# The package of 3D Slicer leaves the "tests" folders out of the Python
# libraries (SlicerBlockInstallPython.cmake), but astropy imports
# astropy.tests.runner when it is imported.
if(Slicer_USE_PYTHONQT AND NOT Slicer_USE_SYSTEM_python)
  set(_site_packages "${Slicer_SUPERBUILD_DIR}/python-install/${PYTHON_SITE_PACKAGES_SUBDIR}")
  install(
    DIRECTORY "${_site_packages}/astropy/tests"
    DESTINATION "${Slicer_INSTALL_ROOT}lib/Python/${PYTHON_SITE_PACKAGES_SUBDIR}/astropy"
    COMPONENT Runtime
    USE_SOURCE_PERMISSIONS
    )
endif()
