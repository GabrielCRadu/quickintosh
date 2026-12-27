// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/photos/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Uses Qt.labs.folderlistmodel, notch SVG icon placeholder (no Apple assets), and bundled
// SIL OFL DM Sans.

import QtQuick
import QtQuick.Effects
import QtCore
import Qt.labs.folderlistmodel
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property string shaderDirOverride: ""
    property string photoOverride: ""

    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false
    readonly property color glassTint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
    readonly property color fgColor: (host.isGlass && host.isLight) ? "#1A1B1E" : "#ffffff"

    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    readonly property string explicitImage: host.photoOverride || host.widgetData?.image || ""
    readonly property string folderPath: host.widgetData?.mediaFolder
        || host.widgetData?.lgPhotosFolder
        || StandardPaths.writableLocation(StandardPaths.PicturesLocation).toString().replace(/^file:\/\//, "")

    property var photos: []
    property int photoIdx: -1
    readonly property string currentPhoto: host.explicitImage !== ""
        ? host.explicitImage
        : (photoIdx >= 0 && photoIdx < photos.length ? photos[photoIdx] : "")

    FolderListModel {
        id: folderModel
        folder: host.explicitImage === "" && host.folderPath !== "" ? ("file://" + host.folderPath) : ""
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif", "*.bmp", "*.avif",
                      "*.JPG", "*.JPEG", "*.PNG", "*.WEBP", "*.GIF", "*.BMP", "*.AVIF"]
        showDirs: false
        showHidden: false
        sortField: FolderListModel.Name
        onStatusChanged: if (status === FolderListModel.Ready) host.rebuild()
        onCountChanged: if (status === FolderListModel.Ready) host.rebuild()
    }

    function rebuild() {
        const list = []
        for (let i = 0; i < folderModel.count; i++) list.push(folderModel.get(i, "filePath"))
        if (host.widgetData?.lgPhotosShuffle) {
            for (let j = list.length - 1; j > 0; j--) {
                const k = Math.floor(Math.random() * (j + 1))
                const t = list[j]; list[j] = list[k]; list[k] = t
            }
        }
        const keep = host.currentPhoto
        host.photos = list
        const at = list.indexOf(keep)
        host.photoIdx = at >= 0 ? at : (list.length > 0 ? 0 : -1)
    }

    Timer {
        interval: Math.max(1, host.widgetData?.lgPhotosIntervalMin ?? 5) * 60 * 1000
        repeat: true
        running: host.explicitImage === "" && host.photos.length > 1 && host.visible && !host.isSnapshot
            && !(host.desktopWidget && typeof RenderingState !== "undefined" && (!!RenderingState.desktopHidden || !!RenderingState.covered))
        onTriggered: host.photoIdx = (host.photoIdx + 1) % host.photos.length
    }

    readonly property real labelSize: Math.max(10, Math.round(Math.min(host.height, 350) * 0.066))

    LgLiquidGlass {
        id: glass
        anchors.fill: parent
        visible: host.themeStyle !== "transparent"
        widgetConfig: host.widgetData
        desktopWidget: host.desktopWidget
        backdropSource: host.backdropSource
        backdropRoot: host.backdropRoot
        mirrorBackdropY: host.mirrorBackdropY
        shaderDir: host.shaderDirOverride.length > 0 ? host.shaderDirOverride : (Quickshell.shellDir + "/assets/shaders/lg-glass/")
        tint: host.glassTint
        fallbackOpacity: (host.isGlass && host.isLight) ? 0.72 : 0.55
        solidMode: host.isSolidMode
        solidColor: "#000000"
    }

    readonly property real _dpr: Math.max(1, QsWindow.window?.screen?.devicePixelRatio ?? 1)
    readonly property int _decodeMax: Math.max(16, Math.ceil(Math.max(host.width, host.height) * host._dpr * 2))

    // Cross-fading photo layer clipped to squircle radius matching LgLiquidGlass
    Item {
        id: photoSrc
        anchors.fill: parent
        visible: false
        layer.enabled: host.currentPhoto !== ""
        property bool frontIsA: true

        function show(path) {
            const back = frontIsA ? imgB : imgA
            if (!path) { imgA.source = ""; imgB.source = ""; return }
            back.source = path.startsWith("file://") ? path : ("file://" + path)
        }

        Image {
            id: imgA; anchors.fill: parent; fillMode: Image.PreserveAspectCrop
            asynchronous: true; autoTransform: true; smooth: true
            sourceSize: Qt.size(host._decodeMax, host._decodeMax)
            opacity: photoSrc.frontIsA ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
            onStatusChanged: if (status === Image.Ready && !photoSrc.frontIsA) photoSrc.frontIsA = true
        }
        Image {
            id: imgB; anchors.fill: parent; fillMode: Image.PreserveAspectCrop
            asynchronous: true; autoTransform: true; smooth: true
            sourceSize: Qt.size(host._decodeMax, host._decodeMax)
            opacity: photoSrc.frontIsA ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
            onStatusChanged: if (status === Image.Ready && photoSrc.frontIsA) photoSrc.frontIsA = false
        }
    }

    onCurrentPhotoChanged: photoSrc.show(host.currentPhoto)
    Component.onCompleted: photoSrc.show(host.currentPhoto)

    LgSquircleMask {
        id: photoMask
        anchors.fill: parent
        cornerRadius: glass.radius
        roundness: glass.roundness
    }

    MultiEffect {
        anchors.fill: parent
        source: photoSrc
        maskEnabled: true
        maskSource: photoMask
        saturation: host.isGlass ? -1.0 : 0.0
        opacity: host.isGlass ? 0.75 : 1.0
        visible: host.currentPhoto !== ""
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // Empty state (matching macOS Tahoe; notch/image.svg instead of Apple flower asset)
    Column {
        anchors.centerIn: parent
        width: parent.width * 0.66
        spacing: Math.round(host.labelSize * 0.6)
        visible: host.currentPhoto === ""

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(Math.min(host.width, host.height) * 0.43)
            height: width
            radius: Math.round(width * 0.24)
            gradient: Gradient {
                GradientStop { position: 0.0; color: host.isGlass ? Qt.rgba(1, 1, 1, 0.20) : "#3a3a3a" }
                GradientStop { position: 1.0; color: host.isGlass ? Qt.rgba(1, 1, 1, 0.10) : "#1e1e1e" }
            }
            border.width: 1
            border.color: host.isGlass ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(1, 1, 1, 0.12)

            Image {
                id: placeholderRaw
                anchors.centerIn: parent; width: parent.width * 0.50; height: width
                source: Qt.resolvedUrl("../../../assets/icons/notch/image.svg")
                fillMode: Image.PreserveAspectFit; smooth: true; visible: false
            }
            MultiEffect {
                anchors.fill: placeholderRaw; source: placeholderRaw
                colorization: 1.0; colorizationColor: host.fgColor; opacity: 0.72
            }
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: host.fgColor
            opacity: host.isGlass ? 0.40 : 0.58
            font.family: host.fontName
            font.weight: host.hasUserFont ? Font.Bold : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
            font.pixelSize: host.labelSize
            lineHeight: 0.95
            text: I18n.tr("Photos will appear here when they are finished processing")
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: host.currentPhoto !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (host.currentPhoto !== "") {
                const path = host.currentPhoto.replace(/^file:\/\//, "")
                Quickshell.execDetached(["xdg-open", path])
            }
        }
    }
}
