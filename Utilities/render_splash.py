"""Splash screen of SlicerAstroApp: artwork (PNG) and previews of the live
layer (version, loading message, progress bar). Run in SlicerAstroApp:
SlicerAstro --python-script render_splash.py <logo.svg> <output folder>
(the 3D rendering of the sample WEIN069: its main source with the tidal
tails, as the Workbench renders it, at the maximum quality)"""
import math
import os
import random
import sys
import traceback

import qt
import slicer

W, H = 1200, 640
INK = qt.QColor("#0B0F1A")


def font(family, size, weight=qt.QFont.Normal, spacing=0.0):
    f = qt.QFont(family)
    f.setPixelSize(size)
    f.setWeight(weight)
    if spacing:
        f.setLetterSpacing(qt.QFont.AbsoluteSpacing, spacing)
    return f


def grab(view):
    import vtk
    from vtk.util.numpy_support import vtk_to_numpy
    view.forceRender()
    w2i = vtk.vtkWindowToImageFilter()
    w2i.SetInput(view.renderWindow())
    w2i.SetInputBufferTypeToRGB()
    w2i.ReadFrontBufferOff()
    w2i.Update()
    output = w2i.GetOutput()
    width, height, _ = output.GetDimensions()
    rgb = vtk_to_numpy(output.GetPointData().GetScalars()).reshape(height, width, 3)
    return rgb[::-1].astype(float) / 255.


def rendering3D(volume):
    """3D rendering of the main source of the cube (the Workbench surfaces,
    1.5 sigma higher: no noise), premultiplied colours and coverage from
    renderings on black and on white."""
    import numpy as np
    lm = slicer.app.layoutManager()
    lm.setLayout(slicer.vtkMRMLLayoutNode.SlicerLayoutOneUp3DView)
    for _ in range(40):
        slicer.app.processEvents()
    widget = next(lm.threeDWidget(i) for i in range(lm.threeDViewCount) if lm.threeDWidget(i).isVisible())
    view, viewNode = widget.threeDView(), widget.mrmlViewNode()
    viewNode.SetAxisLabelsVisible(False)
    viewNode.SetBoxVisible(False)
    viewNode.SetOrientationMarkerType(viewNode.OrientationMarkerTypeNone)
    viewNode.SetAttribute("SlicerAstro.Beam3D", "off")
    viewNode.SetVolumeRenderingQuality(slicer.vtkMRMLViewNode.Maximum)
    viewNode.SetVolumeRenderingOversamplingFactor(4.0)
    viewNode.SetVolumeRenderingSurfaceSmoothing(True)
    slicer.modules.astrovolume.logic().SetColorFunctionShift(volume, 1.5 * volume.GetDisplayThreshold())
    view.resetFocalPoint()
    view.resetCamera()
    renderer = view.renderWindow().GetRenderers().GetFirstRenderer()
    camera = renderer.GetActiveCamera()
    camera.Azimuth(-35)
    camera.Elevation(30)
    camera.OrthogonalizeViewUp()
    camera.Zoom(1.25)
    renderer.ResetCameraClippingRange()
    images = []
    for colour in ((0, 0, 0), (1, 1, 1)):
        viewNode.SetBackgroundColor(*colour)
        viewNode.SetBackgroundColor2(*colour)
        for _ in range(10):
            slicer.app.processEvents()
        images.append(grab(view))
    black, white = images
    alpha = np.clip(1 - (white - black).mean(axis=2), 0, 1)
    # the main source: the group of columns (separated by empty columns)
    # with the most emission
    columns = (alpha > 0.02).sum(axis=0)
    groups, current = [], []
    for x, count in enumerate(columns):
        if count:
            current.append(x)
        elif current and x - current[-1] > 15:
            groups.append(current)
            current = []
    if current:
        groups.append(current)
    main = max(groups, key=lambda g: alpha[:, g[0]:g[-1] + 1].sum())
    keep = np.zeros_like(alpha, dtype=bool)
    keep[:, main[0]:main[-1] + 1] = True
    alpha = np.where(keep, alpha, 0)
    black = np.where(keep[..., None], black, 0)
    rows = np.nonzero((alpha > 0.02).any(axis=1))[0]
    r0, r1 = max(0, rows[0] - 10), rows[-1] + 10
    c0, c1 = max(0, main[0] - 10), main[-1] + 10
    rgba = np.dstack([black[r0:r1, c0:c1], alpha[r0:r1, c0:c1]])
    # brighter on the dark artwork
    rgba = np.clip(rgba * 1.6, 0, 1)
    # to a QImage through a PNG (straight alpha)
    import vtk
    from vtk.util.numpy_support import numpy_to_vtk
    straight = rgba.copy()
    covered = straight[..., 3] > 0
    straight[covered, :3] /= straight[covered, 3:4]
    data = (np.clip(straight, 0, 1)[::-1] * 255).astype(np.uint8)
    height, width = data.shape[:2]
    vtkImage = vtk.vtkImageData()
    vtkImage.SetDimensions(width, height, 1)
    vtkImage.GetPointData().SetScalars(numpy_to_vtk(data.reshape(-1, 4), deep=True))
    writer = vtk.vtkPNGWriter()
    writer.SetInputData(vtkImage)
    writer.WriteToMemoryOn()
    writer.Write()
    png = bytes(memoryview(writer.GetResult()))
    image = qt.QImage()
    image.loadFromData(qt.QByteArray(png), "PNG")
    return image


def artwork(cube, logo):
    image = qt.QImage(W, H, qt.QImage.Format_ARGB32_Premultiplied)
    image.fill(INK)
    p = qt.QPainter(image)
    p.setRenderHint(qt.QPainter.Antialiasing)
    p.setRenderHint(qt.QPainter.SmoothPixmapTransform)
    # glow behind the galaxy
    glow = qt.QRadialGradient(qt.QPointF(915, 300), 460)
    glow.setColorAt(0.0, qt.QColor(27, 31, 74, 210))
    glow.setColorAt(1.0, qt.QColor(11, 15, 26, 0))
    p.fillRect(image.rect(), qt.QBrush(glow))
    # stars (fixed seed)
    random.seed(2403)
    for _ in range(260):
        x, y = random.uniform(0, W), random.uniform(0, H)
        r = random.choice([0.6, 0.7, 0.8, 1.0, 1.2, 1.6])
        alpha = random.randint(60, 200)
        colour = random.choice(["#E7EBF3", "#E7EBF3", "#A9B3C8", "#FFF3D6", "#4FD1E0"])
        c = qt.QColor(colour)
        c.setAlpha(alpha)
        p.setPen(qt.Qt.NoPen)
        p.setBrush(c)
        p.drawEllipse(qt.QPointF(x, y), r, r)
    fade = qt.QLinearGradient(qt.QPointF(560, 0), qt.QPointF(820, 0))
    fade.setColorAt(0.0, qt.QColor(11, 15, 26, 255))
    fade.setColorAt(1.0, qt.QColor(11, 15, 26, 0))
    p.fillRect(qt.QRectF(0, 0, 820, H), qt.QBrush(fade))
    # the 3D rendering of WEIN069 (main source), right of the subtitle
    rendering = rendering3D(cube).scaled(400, 400, qt.Qt.KeepAspectRatio, qt.Qt.SmoothTransformation)
    p.drawImage(qt.QPointF(min(985 - rendering.width() / 2, W - 20 - rendering.width()),
                           320 - rendering.height() / 2), rendering)
    # logo and name
    p.drawPixmap(70, 150, qt.QIcon(logo).pixmap(170, 170))
    p.setPen(qt.QColor("#E7EBF3"))
    p.setFont(font("Atkinson Hyperlegible Next", 64, qt.QFont.Bold))
    p.drawText(qt.QRectF(258, 168, 700, 90), qt.Qt.AlignLeft | qt.Qt.AlignVCenter, "SlicerAstro")
    p.setPen(qt.QColor("#A9B3C8"))
    p.setFont(font("Atkinson Hyperlegible Next", 20))
    p.drawText(qt.QRectF(262, 250, 700, 40), qt.Qt.AlignLeft | qt.Qt.AlignVCenter,
               "3D visualisation and analysis of astronomical data cubes")
    p.setPen(qt.QColor("#8592AC"))
    p.setFont(font("Atkinson Hyperlegible Next", 12, qt.QFont.Bold, 1.2))
    p.drawText(qt.QRectF(70, H - 52, 700, 20), qt.Qt.AlignLeft | qt.Qt.AlignVCenter,
               "BUILT ON 3D SLICER  ·  WEIN069, WSRT (RAMATSOKU ET AL. 2016)")
    p.end()
    return image


def live(art, version, message, fraction):
    """The live layer drawn by the application at each loading message."""
    image = art.copy()
    p = qt.QPainter(image)
    p.setRenderHint(qt.QPainter.Antialiasing)
    p.setPen(qt.QColor("#F2B24C"))
    p.setFont(font("Atkinson Hyperlegible Mono", 15, qt.QFont.Medium))
    p.drawText(qt.QRectF(262, 292, 600, 30), qt.Qt.AlignLeft | qt.Qt.AlignVCenter, f"Version {version}")
    # status strip
    x0, x1, y = 70, W - 70, H - 110
    p.setPen(qt.QColor("#A9B3C8"))
    p.setFont(font("Atkinson Hyperlegible Next", 14))
    p.drawText(qt.QRectF(x0, y - 30, 800, 24), qt.Qt.AlignLeft | qt.Qt.AlignVCenter, message)
    p.setPen(qt.QColor("#8592AC"))
    p.setFont(font("Atkinson Hyperlegible Mono", 13))
    p.drawText(qt.QRectF(x1 - 200, y - 30, 200, 24), qt.Qt.AlignRight | qt.Qt.AlignVCenter, f"{round(fraction * 100)} %")
    track = qt.QPainterPath()
    track.addRoundedRect(qt.QRectF(x0, y, x1 - x0, 6), 3, 3)
    p.fillPath(track, qt.QColor("#26304A"))
    bar = qt.QPainterPath()
    bar.addRoundedRect(qt.QRectF(x0, y, (x1 - x0) * fraction, 6), 3, 3)
    p.fillPath(bar, qt.QColor("#F2B24C"))
    p.end()
    return image


def main():
    try:
        logo, out = sys.argv[1:3]
        os.makedirs(out, exist_ok=True)
        slicer.util.mainWindow().setGeometry(0, 0, 2400, 1500)
        import AstroSampleData
        volume = AstroSampleData.AstroSampleDataLogic().downloadSample("WEIN069")
        for _ in range(80):
            slicer.app.processEvents()
        art = artwork(volume, logo)
        print("saved", art.save(os.path.join(out, "SplashScreen.png")))
        for name, message, fraction in (("start", "Initializing Python", 0.08),
                                        ("modules", "Loading module AstroMomentMaps", 0.56),
                                        ("end", "Opening the Workbench", 0.97)):
            print("saved", live(art, "2.0.0", message, fraction).save(os.path.join(out, f"splash-{name}.png")))
    except Exception:
        traceback.print_exc()
    finally:
        slicer.util.exit(0)


# after the start of the application (the Workbench renders the cubes)
qt.QTimer.singleShot(5000, main)
