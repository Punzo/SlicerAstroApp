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
#include "qSlicerAstroAppMainWindow_p.h"

// Qt includes
#include <QAction>
#include <QIcon>
#include <QMenu>

// Slicer includes
#include "qSlicerAboutDialog.h"
#include "qSlicerApplication.h"

//-----------------------------------------------------------------------------
// qSlicerAstroAppMainWindowPrivate methods

qSlicerAstroAppMainWindowPrivate::qSlicerAstroAppMainWindowPrivate(qSlicerAstroAppMainWindow& object)
  : Superclass(object)
{
}

//-----------------------------------------------------------------------------
qSlicerAstroAppMainWindowPrivate::~qSlicerAstroAppMainWindowPrivate() = default;

//-----------------------------------------------------------------------------
void qSlicerAstroAppMainWindowPrivate::init()
{
#if (QT_VERSION < QT_VERSION_CHECK(6, 0, 0))
  QApplication::setAttribute(Qt::AA_UseHighDpiPixmaps);
#endif
  this->Superclass::init();
}

//-----------------------------------------------------------------------------
void qSlicerAstroAppMainWindowPrivate::setupUi(QMainWindow* mainWindow)
{
  //----------------------------------------------------------------------------
  // Add actions
  //----------------------------------------------------------------------------
  QAction* helpAboutSlicerAstroAppAction = new QAction(mainWindow);
  helpAboutSlicerAstroAppAction->setObjectName("HelpAboutSlicerAstroAppAction");
  helpAboutSlicerAstroAppAction->setText(
    qSlicerAstroAppMainWindow::tr("About %1").arg(qSlicerApplication::application()->mainApplicationDisplayName()));

  //----------------------------------------------------------------------------
  // Calling "setupUi()" after adding the actions above allows the call
  // to "QMetaObject::connectSlotsByName()" done in "setupUi()" to
  // successfully connect each slot with its corresponding action.
  this->Superclass::setupUi(mainWindow);

  this->HelpMenu->addAction(helpAboutSlicerAstroAppAction);

  //----------------------------------------------------------------------------
  // Configure
  //----------------------------------------------------------------------------
  QIcon icon;
  for (const char* size : {"Small", "Medium", "Large", "XLarge"})
    {
    icon.addFile(QString(":/Icons/%1/DesktopIcon.png").arg(size));
    }
  mainWindow->setWindowIcon(icon);
}

//-----------------------------------------------------------------------------
// qSlicerAstroAppMainWindow methods

//-----------------------------------------------------------------------------
qSlicerAstroAppMainWindow::qSlicerAstroAppMainWindow(QWidget* windowParent)
  : Superclass(new qSlicerAstroAppMainWindowPrivate(*this), windowParent)
{
  Q_D(qSlicerAstroAppMainWindow);
  d->init();
}

//-----------------------------------------------------------------------------
qSlicerAstroAppMainWindow::qSlicerAstroAppMainWindow(qSlicerAstroAppMainWindowPrivate* pimpl, QWidget* windowParent)
  : Superclass(pimpl, windowParent)
{
  // init() is called by derived class.
}

//-----------------------------------------------------------------------------
qSlicerAstroAppMainWindow::~qSlicerAstroAppMainWindow() = default;

//-----------------------------------------------------------------------------
void qSlicerAstroAppMainWindow::on_HelpAboutSlicerAstroAppAction_triggered()
{
  qSlicerAboutDialog about(this);
  about.setLogo(QPixmap(":/Logo.png"));
  about.exec();
}
