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

==============================================================================*/

#ifndef __qSlicerAstroAppSplashScreen_h
#define __qSlicerAstroAppSplashScreen_h

// Qt includes
#include <QSplashScreen>

// SlicerAstroApp includes
#include "qSlicerAstroAppExport.h"

class qSlicerAbstractModuleFactoryManager;

/// \brief Splash screen of SlicerAstro: the artwork (Resources/Images/
/// SplashScreen.png) with a live layer drawn at each step of the startup: the
/// version, the loading message and a progress bar.
///
/// The progress follows the module factory manager of 3D Slicer: modules
/// registered, instantiated and loaded. Coordinates of the design (1200 x 640,
/// deps/design-tools/splash/render_splash.py), scaled to the logical size of
/// the artwork.
class Q_SLICERASTRO_APP_EXPORT qSlicerAstroAppSplashScreen : public QSplashScreen
{
  Q_OBJECT

public:
  typedef QSplashScreen Superclass;
  explicit qSlicerAstroAppSplashScreen(const QString& version);
  ~qSlicerAstroAppSplashScreen() override;

  /// Updates the splash screen with the modules registered, instantiated and
  /// loaded by the factory manager
  void observe(qSlicerAbstractModuleFactoryManager* factoryManager);

  /// Fraction of the startup done (0 to 1)
  double progress() const;

public slots:
  /// Message and progress, drawn at once
  void setStep(const QString& message, double fraction);

protected slots:
  void onModulesRegistered(const QStringList& moduleNames);
  void onModuleAboutToBeInstantiated(const QString& moduleName);
  void onModuleLoaded(const QString& moduleName);

protected:
  /// Shown at once: QSplashScreen waits one second, while it is shown, for a
  /// window that is only mapped afterwards
  bool event(QEvent* event) override;
  void drawContents(QPainter* painter) override;

private:
  QString Version;
  double Fraction{0.};
  int NumberOfModules{0};
  int NumberOfInstantiatedModules{0};
  int NumberOfLoadedModules{0};
};

#endif
