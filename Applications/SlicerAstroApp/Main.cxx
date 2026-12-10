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
#include <QSettings>
#include <QSplashScreen>
#include <QStandardPaths>
#include <QWidget>

// STD includes
#include <cstring>
#include <iostream>
#include <string>
#include <utility>
#include <vector>

#ifdef _WIN32
# ifndef NOMINMAX
#  define NOMINMAX
# endif
# ifndef WIN32_LEAN_AND_MEAN
#  define WIN32_LEAN_AND_MEAN
# endif
# include <windows.h>
# include <objbase.h>  // IID_PPV_ARGS
# include <propsys.h>  // IPropertyStore
# include <shellapi.h> // SHGetPropertyStoreForWindow
# include <shobjidl.h> // SetCurrentProcessExplicitAppUserModelID
# ifdef _MSC_VER
#  pragma comment(lib, "shell32.lib")
# endif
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
// Windows: the taskbar matches the windows of an application to its
// executable, SlicerAstroApp-real.exe, which the launcher (SlicerAstro.exe)
// starts after setting the paths of the libraries: a window pinned to the
// taskbar started SlicerAstroApp-real.exe directly, which fails
// (CTKWidgets.dll not found). An application user model id for the process
// (before its first window) and for the main window, with the launcher as
// relaunch command of the main window, make a pin start the launcher and
// group the windows of the application under the pin. One id per installed
// version (each version is installed in its own folder, with its launcher).
#ifdef _WIN32
std::wstring WindowsAppUserModelID()
{
  QString version = QString(Slicer_MAIN_PROJECT_VERSION_FULL);
  for (QChar& character : version)
    {
    if (!character.isLetterOrNumber() && character != QLatin1Char('.') && character != QLatin1Char('-'))
      {
      character = QLatin1Char('-');
      }
    }
  return QString("KapteynAstronomicalInstitute.SlicerAstro.%1").arg(version).left(128).toStdWString();
}
#endif

//----------------------------------------------------------------------------
void SetWindowsAppUserModelID()
{
#ifdef _WIN32
  SetCurrentProcessExplicitAppUserModelID(WindowsAppUserModelID().c_str());
#endif
}

//----------------------------------------------------------------------------
void SetWindowsTaskbarRelaunchCommand(const qSlicerApplication& app, QWidget* window)
{
#ifdef _WIN32
  const QString launcher = QDir::cleanPath(app.launcherExecutableFilePath());
  if (window == nullptr || launcher.isEmpty() || !QFileInfo(launcher).isFile())
    {
    return;
    }
  IPropertyStore* store = nullptr;
  if (FAILED(SHGetPropertyStoreForWindow(reinterpret_cast<HWND>(window->winId()), IID_PPV_ARGS(&store))))
    {
    qWarning("SlicerAstro: the relaunch command of the taskbar is not set");
    return;
    }
  // the System.AppUserModel properties (propkey.h), the id set last
  const GUID appUserModel = {0x9F4C2855, 0x9F79, 0x4B39, {0xA8, 0xD0, 0xE1, 0xD4, 0x2D, 0xE1, 0xD5, 0xF3}};
  const std::wstring path = QDir::toNativeSeparators(launcher).toStdWString();
  const std::pair<DWORD, std::wstring> properties[] = {
    {2, L"\"" + path + L"\""},                     // RelaunchCommand
    {3, path + L",0"},                             // RelaunchIconResource
    {4, app.applicationName().toStdWString()},     // RelaunchDisplayNameResource
    {5, WindowsAppUserModelID()},                  // ID
  };
  for (const auto& property : properties)
    {
    const PROPERTYKEY key = {appUserModel, property.first};
    PROPVARIANT value = {};
    value.vt = VT_LPWSTR;
    // copied by the store
    value.pwszVal = const_cast<LPWSTR>(property.second.c_str());
    store->SetValue(key, value);
    }
  store->Commit();
  store->Release();
#else
  Q_UNUSED(app);
  Q_UNUSED(window);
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
// The recent files of the home page of SlicerAstro: up to 50 (the most of 3D
// Slicer, Settings > General) in place of 10. New settings get 50 from
// DefaultSettings.ini; the settings of before, which kept the 10 written by
// 3D Slicer, get 50 once (a number chosen by the user stays).
void RaiseRecentFiles()
{
  QSettings settings;
  const QString raised = "SlicerAstro/RecentFilesRaised";
  if (settings.value(raised).toBool())
    {
    return;
    }
  const QString key = "RecentlyLoadedFiles/NumberToKeep";
  if (!settings.contains(key) || settings.value(key).toInt() == 10)
    {
    settings.setValue(key, 50);
    }
  settings.setValue(raised, true);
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
  // Windows: the application user model id before the first window
  SetWindowsAppUserModelID();

  RaiseRecentFiles();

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
    // Windows: a pin of the window on the taskbar starts the launcher
    SetWindowsTaskbarRelaunchCommand(app, window.data());
    }

  return app.exec();
}

} // end of anonymous namespace

#include "qSlicerApplicationMainWrapper.cxx"
