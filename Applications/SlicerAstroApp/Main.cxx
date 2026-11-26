/*==============================================================================

  Copyright (c) Kapteyn Astronomical Institute
  University of Groningen, Groningen, Netherlands. All Rights Reserved.

  See LICENSE for details.

  Unless required by applicable law or agreed to in writing, software
  distributed under the License is distributed on an "AS IS" BASIS,
  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  See the License for the specific language governing permissions and
  limitations under the License.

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
#include <QSplashScreen>

// STD includes
#include <cstring>
#include <iostream>
#include <vector>

namespace
{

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

  QScopedPointer<qSlicerAstroAppSplashScreen> splashScreen;
  if (showSplashScreen)
    {
    splashScreen.reset(new qSlicerAstroAppSplashScreen(Slicer_MAIN_PROJECT_VERSION_FULL));
    splashScreen->show();
    splashScreen->setStep(qSlicerAstroAppSplashScreen::tr("Initializing"), 0.02);
    splashScreen->observe(app.moduleManager()->factoryManager());
    // a new-line character on the output hides the splash screen of the
    // application launcher (as 3D Slicer does with its splash screen)
    std::cout << std::endl;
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
