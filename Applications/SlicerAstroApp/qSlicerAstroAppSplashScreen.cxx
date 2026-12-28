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

// SlicerAstroApp includes
#include "qSlicerAstroAppSplashScreen.h"

// Slicer includes
#include <qSlicerAbstractModuleFactoryManager.h>
#include <qSlicerModuleFactoryManager.h>

// Qt includes
#include <QEvent>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QPainter>
#include <QPainterPath>
#include <QStringList>

// STD includes
#include <algorithm>
#include <cmath>

namespace
{
// size of the design of the splash screen (render_splash.py)
const double DesignWidth = 1200.;
const double DesignHeight = 640.;

// the fonts of the SlicerAstro theme, registered before the extension loads
void RegisterFonts()
{
  static bool registered = false;
  if (registered)
    {
    return;
    }
  registered = true;
  const QStringList files = {"AtkinsonHyperlegibleNext-Regular.ttf", "AtkinsonHyperlegibleMono-Medium.ttf",
                             "AtkinsonHyperlegibleMono-Regular.ttf"};
  for (const QString& file : files)
    {
    QFontDatabase::addApplicationFont(QString(":/Fonts/%1").arg(file));
    }
}

QFont DesignFont(const QString& family, int pixelSize, QFont::Weight weight = QFont::Normal)
{
  QFont font(family);
  font.setPixelSize(pixelSize);
  font.setWeight(weight);
  return font;
}

QPixmap Artwork()
{
  QPixmap pixmap(":/SplashScreen.png");
  // as the splash screen of 3D Slicer and of the application launcher: the
  // artwork at its pixel size on the screen (no scaling for high DPI)
  QGuiApplication* application = qobject_cast<QGuiApplication*>(QCoreApplication::instance());
  if (application)
    {
    pixmap.setDevicePixelRatio(application->devicePixelRatio());
    }
  return pixmap;
}
}

//-----------------------------------------------------------------------------
qSlicerAstroAppSplashScreen::qSlicerAstroAppSplashScreen(const QString& version)
  : Superclass(Artwork(), Qt::WindowStaysOnTopHint)
  , Version(version)
{
  this->setObjectName("SlicerAstroAppSplashScreen");
  RegisterFonts();
}

//-----------------------------------------------------------------------------
qSlicerAstroAppSplashScreen::~qSlicerAstroAppSplashScreen() = default;

//-----------------------------------------------------------------------------
void qSlicerAstroAppSplashScreen::observe(qSlicerAbstractModuleFactoryManager* factoryManager)
{
  if (!factoryManager)
    {
    return;
    }
  QObject::connect(factoryManager, &qSlicerAbstractModuleFactoryManager::modulesRegistered,
                   this, &qSlicerAstroAppSplashScreen::onModulesRegistered);
  QObject::connect(factoryManager, &qSlicerAbstractModuleFactoryManager::moduleAboutToBeInstantiated,
                   this, &qSlicerAstroAppSplashScreen::onModuleAboutToBeInstantiated);
  qSlicerModuleFactoryManager* moduleFactoryManager = qobject_cast<qSlicerModuleFactoryManager*>(factoryManager);
  if (moduleFactoryManager)
    {
    QObject::connect(moduleFactoryManager, &qSlicerModuleFactoryManager::moduleLoaded,
                     this, &qSlicerAstroAppSplashScreen::onModuleLoaded);
    }
}

//-----------------------------------------------------------------------------
double qSlicerAstroAppSplashScreen::progress() const
{
  return this->Fraction;
}

//-----------------------------------------------------------------------------
void qSlicerAstroAppSplashScreen::setStep(const QString& message, double fraction)
{
  // the bar never goes back
  this->Fraction = std::max(this->Fraction, std::min(1., std::max(0., fraction)));
  // drawn now (the startup blocks the event loop): QSplashScreen repaints
  this->showMessage(message);
}

//-----------------------------------------------------------------------------
void qSlicerAstroAppSplashScreen::onModulesRegistered(const QStringList& moduleNames)
{
  this->NumberOfModules += moduleNames.count();
  this->setStep(tr("Modules found: %1").arg(this->NumberOfModules), 0.05);
}

//-----------------------------------------------------------------------------
void qSlicerAstroAppSplashScreen::onModuleAboutToBeInstantiated(const QString& moduleName)
{
  // instantiating the modules: 5 % to 35 %
  this->NumberOfInstantiatedModules++;
  const double done = static_cast<double>(this->NumberOfInstantiatedModules) / std::max(1, this->NumberOfModules);
  this->setStep(tr("Instantiating module %1").arg(moduleName), 0.05 + 0.30 * std::min(1., done));
}

//-----------------------------------------------------------------------------
void qSlicerAstroAppSplashScreen::onModuleLoaded(const QString& moduleName)
{
  // loading the modules (the instantiated ones): 35 % to 95 %
  this->NumberOfLoadedModules++;
  const int total = std::max(1, std::min(this->NumberOfModules, this->NumberOfInstantiatedModules));
  const double done = std::min(1., static_cast<double>(this->NumberOfLoadedModules) / total);
  if (done >= 1.)
    {
    this->setStep(tr("Opening the Workbench"), 0.97);
    return;
    }
  this->setStep(tr("Loading module %1").arg(moduleName), 0.35 + 0.60 * done);
}

//-----------------------------------------------------------------------------
bool qSlicerAstroAppSplashScreen::event(QEvent* event)
{
  // Qt 6: QSplashScreen processes the events in its show event until its
  // window is mapped, but the window is only mapped after this event: always
  // the time limit of one second, at each start of the application.
  if (event->type() == QEvent::Show)
    {
    return this->QWidget::event(event);
    }
  return this->Superclass::event(event);
}

//-----------------------------------------------------------------------------
void qSlicerAstroAppSplashScreen::drawContents(QPainter* painter)
{
  // the live layer of the design (Utilities/render_splash.py: live()), over
  // the artwork
  const QPixmap artwork = this->pixmap();
  const QSizeF size = QSizeF(artwork.size()) / artwork.devicePixelRatio();
  painter->save();
  painter->setRenderHint(QPainter::Antialiasing);
  painter->setRenderHint(QPainter::TextAntialiasing);
  painter->scale(size.width() / DesignWidth, size.height() / DesignHeight);

  painter->setPen(QColor("#F2B24C"));
  painter->setFont(DesignFont("Atkinson Hyperlegible Mono", 15, QFont::Medium));
  painter->drawText(QRectF(262, 292, 600, 30), Qt::AlignLeft | Qt::AlignVCenter, tr("Version %1").arg(this->Version));

  // status strip: message, percentage and bar
  const double x0 = 70., x1 = DesignWidth - 70., y = DesignHeight - 110.;
  painter->setPen(QColor("#A9B3C8"));
  painter->setFont(DesignFont("Atkinson Hyperlegible Next", 14));
  painter->drawText(QRectF(x0, y - 30, 800, 24), Qt::AlignLeft | Qt::AlignVCenter, this->message());
  painter->setPen(QColor("#8592AC"));
  painter->setFont(DesignFont("Atkinson Hyperlegible Mono", 13));
  painter->drawText(QRectF(x1 - 200, y - 30, 200, 24), Qt::AlignRight | Qt::AlignVCenter,
                    QString("%1 %").arg(std::lround(this->Fraction * 100.)));
  QPainterPath track;
  track.addRoundedRect(QRectF(x0, y, x1 - x0, 6), 3, 3);
  painter->fillPath(track, QColor("#26304A"));
  if (this->Fraction > 0.)
    {
    QPainterPath bar;
    bar.addRoundedRect(QRectF(x0, y, (x1 - x0) * this->Fraction, 6), 3, 3);
    painter->fillPath(bar, QColor("#F2B24C"));
    }
  painter->restore();
}
