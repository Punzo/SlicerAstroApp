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

#ifndef __qSlicerAstroAppMainWindow_p_h
#define __qSlicerAstroAppMainWindow_p_h

// SlicerAstroApp includes
#include "qSlicerAstroAppMainWindow.h"

// Slicer includes
#include "qSlicerMainWindow_p.h"

//-----------------------------------------------------------------------------
class Q_SLICERASTRO_APP_EXPORT qSlicerAstroAppMainWindowPrivate
  : public qSlicerMainWindowPrivate
{
  Q_DECLARE_PUBLIC(qSlicerAstroAppMainWindow);
public:
  typedef qSlicerMainWindowPrivate Superclass;
  qSlicerAstroAppMainWindowPrivate(qSlicerAstroAppMainWindow& object);
  ~qSlicerAstroAppMainWindowPrivate() override;

  void init() override;
  /// Reimplemented for custom behavior
  void setupUi(QMainWindow* mainWindow) override;
  /// The window opens maximized, unless the one of the last time is restored
  void maximizeNewWindow();
};

#endif
