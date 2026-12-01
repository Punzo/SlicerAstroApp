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

#ifndef __qSlicerAstroAppMainWindow_h
#define __qSlicerAstroAppMainWindow_h

// SlicerAstroApp includes
#include "qSlicerAstroAppExport.h"
class qSlicerAstroAppMainWindowPrivate;

// Slicer includes
#include "qSlicerMainWindow.h"

/// \brief Main window of SlicerAstro: the main window of 3D Slicer with the
/// icon and the About entry of the application. Everything else (theme,
/// AstroWorkbench, menus) comes from the SlicerAstro extension.
class Q_SLICERASTRO_APP_EXPORT qSlicerAstroAppMainWindow : public qSlicerMainWindow
{
  Q_OBJECT
public:
  typedef qSlicerMainWindow Superclass;

  qSlicerAstroAppMainWindow(QWidget* parent = nullptr);
  ~qSlicerAstroAppMainWindow() override;

public slots:
  void on_HelpAboutSlicerAstroAppAction_triggered();

protected:
  qSlicerAstroAppMainWindow(qSlicerAstroAppMainWindowPrivate* pimpl, QWidget* parent);

private:
  Q_DECLARE_PRIVATE(qSlicerAstroAppMainWindow);
  Q_DISABLE_COPY(qSlicerAstroAppMainWindow);
};

#endif
