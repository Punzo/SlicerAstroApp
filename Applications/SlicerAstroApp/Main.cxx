/*==============================================================================

  Copyright (c) Kapteyn Astronomical Institute
  University of Groningen, Groningen, Netherlands. All Rights Reserved.

  See LICENSE for details.

  Unless required by applicable law or agreed to in writing, software
  distributed under the License is distributed on an "AS IS" BASIS,
  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  See the License for the specific language governing permissions and
  limitations under the License.

  This file was originally developed by Davide Punzo, punzodavide@hotmail.it.

  Based on the SlicerCustomAppTemplate (Kitware, Inc.).

==============================================================================*/

// SlicerAstroApp includes
#include "qSlicerAstroAppMainWindow.h"
#include "qSlicerAstroAppSplashScreen.h"
#include "Widgets/qAppStyle.h"

// Slicer includes
#include "qSlicerApplication.h"
#include "qSlicerApplicationHelper.h"
#include "qSlicerCommandOptions.h"
#include "qSlicerModuleManager.h"
#include "vtkSlicerConfigure.h" // For Slicer_MAIN_PROJECT_APPLICATION_NAME
#include "vtkSlicerVersionConfigure.h" // For Slicer_MAIN_PROJECT_VERSION_FULL

// Qt includes
#include <QByteArray>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QSaveFile>
#include <QSplashScreen>
#include <QStandardPaths>

// STD includes
#include <cstring>
#include <iostream>
#include <vector>

#if defined(_WIN32) && !defined(Slicer_BUILD_WIN32_CONSOLE)
# ifndef NOMINMAX
#  define NOMINMAX
# endif
# ifndef WIN32_LEAN_AND_MEAN
#  define WIN32_LEAN_AND_MEAN
# endif
# include <windows.h>
#endif

namespace
{

//----------------------------------------------------------------------------
// A new-line character on the output of the process hides the splash screen
// of the application launcher (as 3D Slicer does with its splash screen).
// The Windows application is not a console application
// (Slicer_BUILD_WIN32_CONSOLE OFF): 3D Slicer then disables the terminal
// outputs and std::cout only goes to the error log, so the launcher kept its
// splash screen until its time limit (3 min) or a click. There the new-line
// character is written to the output handle itself (the pipe of the
// launcher).
void HideLauncherSplashScreen()
{
#if defined(_WIN32) && !defined(Slicer_BUILD_WIN32_CONSOLE)
  HANDLE output = GetStdHandle(STD_OUTPUT_HANDLE);
  if (output != nullptr && output != INVALID_HANDLE_VALUE)
    {
    DWORD written = 0;
    WriteFile(output, "\n", 1, &written, nullptr);
    }
#else
  std::cout << std::endl;
#endif
}

//----------------------------------------------------------------------------
// Qt messages of no use to the users (Qt 6 on Wayland: the text input
// protocol warns for every focused widget), added to the user's rules
void AddLoggingRules()
{
  QByteArray rules = qgetenv("QT_LOGGING_RULES");
  if (!rules.isEmpty())
    {
    rules += ";";
    }
  rules += "qt.qpa.wayland.textinput.warning=false";
  qputenv("QT_LOGGING_RULES", rules);
}

//----------------------------------------------------------------------------
// The contents of a file written only when they change (atomically)
void WriteIfChanged(const QString& path, const QByteArray& contents)
{
  QFile existing(path);
  if (existing.open(QIODevice::ReadOnly) && existing.readAll() == contents)
    {
    return;
    }
  existing.close();
  QDir().mkpath(QFileInfo(path).absolutePath());
  QSaveFile file(path);
  if (file.open(QIODevice::WriteOnly))
    {
    file.write(contents);
    file.commit();
    }
}

//----------------------------------------------------------------------------
// A value of the Exec key of a desktop entry: in double quotes, with ", `, $
// and \ escaped (Desktop Entry Specification)
QString DesktopExecArgument(const QString& path)
{
  QString escaped = path;
  escaped.replace('\\', "\\\\");
  for (const QString& character : {QString("\""), QString("`"), QString("$")})
    {
    escaped.replace(character, "\\" + character);
    }
  return QString("\"%1\"").arg(escaped);
}

//----------------------------------------------------------------------------
// Linux desktops (the dock of GNOME, KDE, ...) show the icon and the name of
// an application from its desktop entry, matched to its windows by the
// desktop file name (Wayland: the application id) or WM_CLASS (X11: the
// application name, SlicerAstro). The entry of the copy of SlicerAstro that
// runs (a package or a build tree) is written in the data folder of the
// user (~/.local/share/applications), with the icon of the application.
// Not in testing mode (tests and CI), nor with SLICERASTRO_NO_DESKTOP_ENTRY.
void InstallDesktopEntry(const qSlicerApplication& app)
{
#ifdef Q_OS_LINUX
  if (qSlicerCoreApplication::testAttribute(qSlicerCoreApplication::AA_EnableTesting) ||
      qEnvironmentVariableIsSet("SLICERASTRO_NO_DESKTOP_ENTRY"))
    {
    return;
    }
  const QString launcher = app.launcherExecutableFilePath();
  const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
  if (launcher.isEmpty() || !QFileInfo(launcher).isExecutable() || data.isEmpty())
    {
    return;
    }
  const QString icon = QDir(data).absoluteFilePath("icons/hicolor/256x256/apps/slicerastro.png");
  QFile logo(":/Logo.png");
  if (logo.open(QIODevice::ReadOnly))
    {
    WriteIfChanged(icon, logo.readAll());
    }
  const QStringList lines = {
    "[Desktop Entry]",
    "Type=Application",
    "Name=SlicerAstro",
    "GenericName=Astronomical data cubes",
    "Comment=Visualise, analyse and model 3D spectral data cubes (HI, CO, optical IFU)",
    QString("Exec=%1 %F").arg(DesktopExecArgument(launcher)),
    QString("Icon=%1").arg(icon),
    "Terminal=false",
    "Categories=Science;Astronomy;",
    "Keywords=FITS;HI;radio;astronomy;data cube;",
    "MimeType=image/fits;application/fits;",
    QString("StartupWMClass=%1").arg(app.applicationName()),
    "StartupNotify=true",
  };
  WriteIfChanged(QDir(data).absoluteFilePath("applications/slicerastro.desktop"),
                 (lines.join('\n') + '\n').toUtf8());
#else
  Q_UNUSED(app);
#endif
}

//----------------------------------------------------------------------------
bool HasArgument(int argc, char* argv[], const char* argument)
{
  for (int index = 1; index < argc; index++)
    {
    if (!strcmp(argv[index], argument))
      {
      return true;
      }
    }
  return false;
}

//----------------------------------------------------------------------------
int SlicerAppMain(int argc, char* argv[])
{
  typedef qSlicerAstroAppMainWindow SlicerMainWindowType;

  AddLoggingRules();

  qSlicerApplicationHelper::preInitializeApplication(argv[0], new qAppStyle);

  // The splash screen of the application (version, loading message and
  // progress bar) in place of the one of 3D Slicer: 3D Slicer is started
  // without its splash screen.
  const bool showSplashScreen = !HasArgument(argc, argv, "--no-splash") &&
                                !HasArgument(argc, argv, "--no-main-window") &&
                                !HasArgument(argc, argv, "--help") && !HasArgument(argc, argv, "--version") &&
                                !HasArgument(argc, argv, "--version-full");
  static char noSplashArgument[] = "--no-splash";
  std::vector<char*> arguments(argv, argv + argc);
  if (showSplashScreen)
    {
    arguments.push_back(noSplashArgument);
    }
  arguments.push_back(nullptr);
  // the arguments outlive the application (QCoreApplication keeps them)
  static int applicationArgc = 0;
  applicationArgc = static_cast<int>(arguments.size()) - 1;

  qSlicerApplication app(applicationArgc, arguments.data());
  if (app.returnCode() != -1)
    {
    return app.returnCode();
    }
  // the desktop entry of the application (Linux: the icon in the dock), its
  // id before the first window (the application id on Wayland)
  QGuiApplication::setDesktopFileName("slicerastro");
  InstallDesktopEntry(app);

  QScopedPointer<qSlicerAstroAppSplashScreen> splashScreen;
  if (showSplashScreen)
    {
    splashScreen.reset(new qSlicerAstroAppSplashScreen(Slicer_MAIN_PROJECT_VERSION_FULL));
    splashScreen->show();
    splashScreen->setStep(qSlicerAstroAppSplashScreen::tr("Initializing"), 0.02);
    splashScreen->observe(app.moduleManager()->factoryManager());
    HideLauncherSplashScreen();
    }

  QScopedPointer<SlicerMainWindowType> window;
  // 3D Slicer's own splash screen (not created: --no-splash)
  QScopedPointer<QSplashScreen> slicerSplashScreen;
  const int status = qSlicerApplicationHelper::postInitializeApplication<SlicerMainWindowType>(
        app, slicerSplashScreen, window);
  if (status != EXIT_SUCCESS)
    {
    return status;
    }

  if (!splashScreen.isNull())
    {
    if (!window.isNull())
      {
      splashScreen->finish(window.data());
      }
    else
      {
      splashScreen->close();
      }
    }

  if (!window.isNull())
    {
    QString windowTitle = QString("%1 %2").arg(Slicer_MAIN_PROJECT_APPLICATION_DISPLAY_NAME).arg(Slicer_MAIN_PROJECT_VERSION_FULL);
    window->setWindowTitle(windowTitle);
    }

  return app.exec();
}

} // end of anonymous namespace

#include "qSlicerApplicationMainWrapper.cxx"
