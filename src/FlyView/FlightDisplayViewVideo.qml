import QtQuick
import QtQuick.Controls
import QtQuick.Window

import QGroundControl
import QGroundControl.FlyView
import QGroundControl.FlightMap
import QGroundControl.Controls

Item {
    id:     root
    clip:   true

    property bool useSmallFont: true
    property bool poppedOut:    false

    property double _ar:                (cameraLoader.visible && cameraLoader.status === Loader.Ready)
                                            ? cameraLoader.item.implicitWidth / cameraLoader.item.implicitHeight
                                            : QGroundControl.videoManager.gstreamerEnabled
                                                ? QGroundControl.videoManager.videoSize.width / QGroundControl.videoManager.videoSize.height
                                                : QGroundControl.videoManager.aspectRatio
    property bool   _showGrid:          QGroundControl.settingsManager.videoSettings.gridLines.rawValue
    property var    _dynamicCameras:    globals.activeVehicle ? globals.activeVehicle.cameraManager : null
    property bool   _connected:         globals.activeVehicle ? !globals.activeVehicle.communicationLost : false
    property int    _curCameraIndex:    _dynamicCameras ? _dynamicCameras.currentCamera : 0
    property bool   _isCamera:          _dynamicCameras ? _dynamicCameras.cameras.count > 0 : false
    property var    _camera:            _isCamera ? _dynamicCameras.cameras.get(_curCameraIndex) : null
    property bool   _hasZoom:           _camera && _camera.hasZoom
    property int    _fitMode:           QGroundControl.settingsManager.videoSettings.videoFit.rawValue
    property bool   _showStreamLoader:  QGroundControl.videoManager.decoding
    property bool   _showUvcLoader:     QGroundControl.videoManager.isUvc

    property bool   _isMode_FIT_WIDTH:  _fitMode === 0
    property bool   _isMode_FIT_HEIGHT: _fitMode === 1
    property bool   _isMode_FILL:       _fitMode === 2
    property bool   _isMode_NO_CROP:    _fitMode === 3

    function getWidth()  { return videoBackground.getWidth()  }
    function getHeight() { return videoBackground.getHeight() }

    property double _thermalHeightFactor: 0.85

    // Reparent the SAME VideoOutput to/from the pop-out window
    // The C++ wireWindow handler updates GStreamer visibility via windowChanged signal
    onPoppedOutChanged: {
        if (poppedOut) {
            videoOutputWrapper.parent = popOutVideoContainer
            videoOutputWrapper.x      = 0
            videoOutputWrapper.y      = 0
            videoOutputWrapper.width  = Qt.binding(function() { return popOutVideoContainer.width  })
            videoOutputWrapper.height = Qt.binding(function() { return popOutVideoContainer.height })
        } else {
            videoOutputWrapper.parent = videoBackground
            videoOutputWrapper.x      = Qt.binding(function() { return videoContentArea.x      })
            videoOutputWrapper.y      = Qt.binding(function() { return videoContentArea.y      })
            videoOutputWrapper.width  = Qt.binding(function() { return videoContentArea.width  })
            videoOutputWrapper.height = Qt.binding(function() { return videoContentArea.height })
        }
    }

    //-------------------------------------------------------------------------
    // Pop-out Window
    Window {
        id:      videoPopOutWindow
        title:   qsTr("Camera Stream")
        width:   800
        height:  450
        visible: root.poppedOut
        flags:   Qt.Window | Qt.WindowStaysOnTopHint

        onVisibleChanged: {
            if (!visible) root.poppedOut = false
        }

        Rectangle {
            anchors.fill: parent
            color:        "black"

            Item {
                id:           popOutVideoContainer
                anchors.fill: parent
                // videoOutputWrapper is reparented here when popped out
            }
        }

        // Telemetry — direct Window child, above video
        Rectangle {
            z:               999
            anchors.bottom:  parent.bottom
            anchors.right:   parent.right
            anchors.margins: 8
            width:           420
            height:          115
            color:           Qt.rgba(0, 0, 0, 0.75)
            radius:          6

            Column {
                anchors.fill:    parent
                anchors.margins: 8
                spacing:         5

                Text {
                    text:           globals.activeVehicle ? "\u2713 CONNECTED" : "\u2717 NO VEHICLE"
                    color:          globals.activeVehicle ? "#00ff00" : "#ff4444"
                    font.pixelSize: 13
                    font.bold:      true
                }
                Text {
                    text:           "Alt: "       + (globals.activeVehicle ? globals.activeVehicle.altitudeRelative.valueString + " m"   : "--") +
                                    "   GndSpd: " + (globals.activeVehicle ? globals.activeVehicle.groundSpeed.valueString    + " m/s" : "--") +
                                    "   AirSpd: " + (globals.activeVehicle ? globals.activeVehicle.airSpeed.valueString       + " m/s" : "--")
                    color:          "white"
                    font.pixelSize: 12
                }
                Text {
                    text:           "Hdg: "      + (globals.activeVehicle ? globals.activeVehicle.heading.valueString   + "\u00B0" : "--") +
                                    "   Climb: " + (globals.activeVehicle ? globals.activeVehicle.climbRate.valueString + " m/s"   : "--")
                    color:          "white"
                    font.pixelSize: 12
                }
                Text {
                    property bool _hasGPS: globals.activeVehicle &&
                                           !isNaN(globals.activeVehicle.coordinate.latitude) &&
                                           globals.activeVehicle.coordinate.latitude !== 0
                    text:           "Lat: " + (_hasGPS ? globals.activeVehicle.coordinate.latitude.toFixed(6)  : "No GPS") +
                                    "   Lon: " + (_hasGPS ? globals.activeVehicle.coordinate.longitude.toFixed(6) : "No GPS")
                    color:          _hasGPS ? "white" : "#ffaa00"
                    font.pixelSize: 12
                }
            }
        }
    }

    //-------------------------------------------------------------------------
    // Pop-out toggle button
    Rectangle {
        id:              popOutBtn
        z:               10
        width:           32
        height:          32
        radius:          4
        color:           Qt.rgba(0, 0, 0, 0.6)
        anchors.top:     parent.top
        anchors.right:   parent.right
        anchors.margins: 6
        visible:         false

        QGCLabel {
            anchors.centerIn: parent
            text:             root.poppedOut ? "\u2715" : "\u29c9"
            color:            "white"
            font.pixelSize:   18
        }

        MouseArea {
            anchors.fill: parent
            onClicked:    root.poppedOut = !root.poppedOut
        }
    }

    //-------------------------------------------------------------------------
    // No video background
    Image {
        id:             noVideo
        anchors.fill:   parent
        source:         "/res/NoVideoBackground.jpg"
        fillMode:       Image.PreserveAspectCrop
        visible:        !_showStreamLoader && !_showUvcLoader

        Rectangle {
            anchors.centerIn: parent
            width:            noVideoLabel.contentWidth + ScreenTools.defaultFontPixelHeight
            height:           noVideoLabel.contentHeight + ScreenTools.defaultFontPixelHeight
            radius:           ScreenTools.defaultFontPixelWidth / 2
            color:            "black"
            opacity:          0.5
        }

        QGCLabel {
            id:               noVideoLabel
            text:             QGroundControl.settingsManager.videoSettings.streamEnabled.rawValue ? qsTr("WAITING FOR VIDEO") : qsTr("VIDEO DISABLED")
            font.bold:        true
            color:            "white"
            font.pointSize:   useSmallFont ? ScreenTools.smallFontPointSize : ScreenTools.largeFontPointSize
            anchors.centerIn: parent
        }
    }

    //-------------------------------------------------------------------------
    // Popped-out placeholder shown in main view
    Rectangle {
        anchors.fill: parent
        color:        "black"
        visible:      root.poppedOut && (_showStreamLoader || _showUvcLoader)

        QGCLabel {
            anchors.centerIn: parent
            text:             qsTr("VIDEO IN SEPARATE WINDOW")
            font.bold:        true
            color:            "white"
            font.pointSize:   useSmallFont ? ScreenTools.smallFontPointSize : ScreenTools.largeFontPointSize
        }
    }

    // Telemetry overlay on camera
    Rectangle {
        z:               999
        anchors.bottom:  parent.bottom
        anchors.right:   parent.right
        anchors.margins: 8
        width:           420
        height:          115
        color:           Qt.rgba(0, 0, 0, 0.75)
        radius:          6
        visible:         _showStreamLoader || _showUvcLoader

        Column {
            anchors.fill:    parent
            anchors.margins: 8
            spacing:         5

            Text {
                text:           globals.activeVehicle ? "\u2713 CONNECTED" : "\u2717 NO VEHICLE"
                color:          globals.activeVehicle ? "#00ff00" : "#ff4444"
                font.pixelSize: 13
                font.bold:      true
            }
            Text {
                text:           "Alt: "       + (globals.activeVehicle ? globals.activeVehicle.altitudeRelative.valueString + " m"   : "--") +
                                "   GndSpd: " + (globals.activeVehicle ? globals.activeVehicle.groundSpeed.valueString    + " m/s" : "--") +
                                "   AirSpd: " + (globals.activeVehicle ? globals.activeVehicle.airSpeed.valueString       + " m/s" : "--")
                color:          "white"
                font.pixelSize: 12
            }
            Text {
                text:           "Hdg: "      + (globals.activeVehicle ? globals.activeVehicle.heading.valueString   + "\u00B0" : "--") +
                                "   Climb: " + (globals.activeVehicle ? globals.activeVehicle.climbRate.valueString + " m/s"   : "--")
                color:          "white"
                font.pixelSize: 12
            }
            Text {
                property bool _hasGPS: globals.activeVehicle &&
                                       !isNaN(globals.activeVehicle.coordinate.latitude) &&
                                       globals.activeVehicle.coordinate.latitude !== 0
                text:           "Lat: " + (_hasGPS ? globals.activeVehicle.coordinate.latitude.toFixed(6)  : "No GPS") +
                                "   Lon: " + (_hasGPS ? globals.activeVehicle.coordinate.longitude.toFixed(6) : "No GPS")
                color:          _hasGPS ? "white" : "#ffaa00"
                font.pixelSize: 12
            }
        }
    }


    //-------------------------------------------------------------------------
    Rectangle {
        id:             videoBackground
        anchors.fill:   parent
        color:          "black"
        visible:        (_showStreamLoader || _showUvcLoader) && !root.poppedOut

        function getWidth() {
            if(_ar != 0.0){
                if(_isMode_FIT_HEIGHT
                        || (_isMode_FILL && (root.width/root.height < _ar))
                        || (_isMode_NO_CROP && (root.width/root.height > _ar))){
                    return root.height * _ar
                }
            }
            return root.width
        }
        function getHeight() {
            if(_ar != 0.0){
                if(_isMode_FIT_WIDTH
                        || (_isMode_FILL && (root.width/root.height > _ar))
                        || (_isMode_NO_CROP && (root.width/root.height < _ar))){
                    return root.width * (1 / _ar)
                }
            }
            return root.height
        }

        // Single VideoOutput wrapper — reparented to pop-out, never duplicated
        Item {
            id:     videoOutputWrapper
            x:      videoContentArea.x
            y:      videoContentArea.y
            width:  videoContentArea.width
            height: videoContentArea.height

            Loader {
                id:                 videoStreamLoader
                anchors.fill:       parent
                visible:            _showStreamLoader
                sourceComponent:    videoOutputComponent

                property bool videoDisabled: QGroundControl.settingsManager.videoSettings.videoSource.rawValue === QGroundControl.settingsManager.videoSettings.disabledVideoSource
            }
        }

        Component {
            id: videoOutputComponent
            FlightDisplayViewVideoOutput {}
        }

        Loader {
            id:           cameraLoader
            anchors.fill: videoContentArea
            visible:      _showUvcLoader
            source:       QGroundControl.videoManager.uvcEnabled ? "qrc:/qml/QGroundControl/FlyView/FlightDisplayViewUVC.qml" : "qrc:/qml/QGroundControl/FlyView//FlightDisplayViewDummy.qml"
        }

        Item {
            id:               videoContentArea
            height:           parent.getHeight()
            width:            parent.getWidth()
            anchors.centerIn: parent
            visible:          (_showStreamLoader || _showUvcLoader) && !root.poppedOut

            Item {
                anchors.fill: parent
                visible:      _showGrid && !QGroundControl.videoManager.fullScreen

                Rectangle { color: Qt.rgba(1,1,1,0.5); height: parent.height; width: 1; x: parent.width * 0.33 }
                Rectangle { color: Qt.rgba(1,1,1,0.5); height: parent.height; width: 1; x: parent.width * 0.66 }
                Rectangle { color: Qt.rgba(1,1,1,0.5); width: parent.width; height: 1; y: parent.height * 0.33 }
                Rectangle { color: Qt.rgba(1,1,1,0.5); width: parent.width; height: 1; y: parent.height * 0.66 }
            }

            //-- Artificial Horizon overlay (transparent canvas over real video)
            Canvas {
                id:           horizonCanvas
                anchors.fill: parent
                z:            5

                property real roll:  globals.activeVehicle ? globals.activeVehicle.roll.rawValue  : 0
                property real pitch: globals.activeVehicle ? globals.activeVehicle.pitch.rawValue : 0

                onRollChanged:  requestPaint()
                onPitchChanged: requestPaint()

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 8

                    var cx = width  / 2
                    var cy = height / 2
                    var r  = Math.min(cx, cy) * 0.65

                    ctx.save()
                    ctx.translate(cx, cy)
                    ctx.rotate(-roll * Math.PI / 180)

                    ctx.strokeStyle  = "#00ff00"
                    ctx.lineWidth    = 2.0
                    ctx.font         = "bold 13px Arial"
                    ctx.fillStyle    = "#00ff00"
                    ctx.textBaseline = "middle"

                    for (var deg = -30; deg <= 30; deg += 5) {
                        if (deg === 0) continue
                        var yOff = (deg + pitch) * r / 45
                        var hw   = (deg % 10 === 0) ? r * 0.30 : r * 0.14
                        ctx.beginPath()
                        ctx.moveTo(-hw, -yOff)
                        ctx.lineTo( hw, -yOff)
                        ctx.stroke()
                        if (deg % 10 === 0) {
                            ctx.fillText(Math.abs(deg).toString(), hw + 6, -yOff)
                        }
                    }

                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.5
                    ctx.beginPath()
                    ctx.moveTo(-r, 0)
                    ctx.lineTo( r, 0)
                    ctx.stroke()

                    ctx.restore()

                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.5
                    ctx.beginPath()
                    ctx.moveTo(cx - 30, cy); ctx.lineTo(cx -  8, cy)
                    ctx.moveTo(cx +  8, cy); ctx.lineTo(cx + 30, cy)
                    ctx.moveTo(cx, cy -  6); ctx.lineTo(cx, cy +  6)
                    ctx.stroke()
                }
            }

            //-- Airspeed scrolling tape (left)
            Canvas {
                id:     airspeedTape
                anchors {
                    left:           parent.left
                    verticalCenter: parent.verticalCenter
                }
                width:  ScreenTools.defaultFontPixelWidth * 11
                height: parent.height * 0.6
                z:      6

                property real value: globals.activeVehicle ? globals.activeVehicle.airSpeed.rawValue : 0
                onValueChanged:      requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    var ctx     = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    var arrowW  = 10
                    var tapeW   = width - arrowW
                    var cy      = height / 2
                    var ppu     = height / 40
                    var cur     = value
                    var fh      = Math.max(10, ScreenTools.defaultFontPixelHeight * 0.85)

                    // Background (no glow)
                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "rgba(0,0,0,0.68)"
                    ctx.fillRect(0, 0, tapeW, height)

                    // Green glow on for ticks and labels
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.save()
                    ctx.beginPath(); ctx.rect(0, 0, tapeW, height); ctx.clip()
                    ctx.strokeStyle  = "#00ff00"
                    ctx.fillStyle    = "#00ff00"
                    ctx.textAlign    = "right"
                    ctx.textBaseline = "middle"
                    for (var v = Math.floor(cur - 25); v <= Math.ceil(cur + 25); v++) {
                        if (v < 0) continue
                        var y = cy - (v - cur) * ppu
                        if (y < 2 || y > height - 2) continue
                        if (v % 10 === 0) {
                            ctx.font      = "bold " + Math.round(fh) + "px Arial"
                            ctx.lineWidth = 2.0
                            ctx.beginPath(); ctx.moveTo(tapeW - 14, y); ctx.lineTo(tapeW, y); ctx.stroke()
                            ctx.fillText(v.toFixed(0), tapeW - 16, y)
                        } else if (v % 5 === 0) {
                            ctx.lineWidth = 1.2
                            ctx.beginPath(); ctx.moveTo(tapeW - 7, y); ctx.lineTo(tapeW, y); ctx.stroke()
                        }
                    }
                    ctx.restore()

                    // Value box (no glow on black fill, glow on border)
                    var boxH = fh * 2.0
                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "#000000"
                    ctx.beginPath(); ctx.rect(0, cy - boxH/2, tapeW, boxH); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath(); ctx.rect(0, cy - boxH/2, tapeW, boxH); ctx.stroke()

                    // Arrow pointing right
                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "#000000"
                    ctx.beginPath()
                    ctx.moveTo(tapeW, cy - 7); ctx.lineTo(tapeW + arrowW, cy); ctx.lineTo(tapeW, cy + 7)
                    ctx.closePath(); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath()
                    ctx.moveTo(tapeW, cy - 7); ctx.lineTo(tapeW + arrowW, cy); ctx.lineTo(tapeW, cy + 7)
                    ctx.closePath(); ctx.stroke()

                    // Value text
                    ctx.fillStyle    = "#00ff00"
                    ctx.font         = "bold " + Math.round(fh * 1.35) + "px Arial"
                    ctx.textAlign    = "center"
                    ctx.textBaseline = "middle"
                    ctx.fillText(cur.toFixed(1), tapeW / 2, cy)

                    // Label
                    ctx.fillStyle = "#00ff00"
                    ctx.font      = "bold " + Math.round(fh * 0.72) + "px Arial"
                    ctx.fillText("AS m/s", tapeW / 2, fh * 0.65)
                }
            }

            //-- Altitude scrolling tape (right, sits left of vspeed)
            Canvas {
                id:     altitudeTape
                anchors {
                    right:          parent.right
                    rightMargin:    ScreenTools.defaultFontPixelWidth * 10
                    verticalCenter: parent.verticalCenter
                }
                width:  ScreenTools.defaultFontPixelWidth * 11
                height: parent.height * 0.6
                z:      6

                property real value: globals.activeVehicle ? globals.activeVehicle.altitudeRelative.rawValue : 0
                onValueChanged:      requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    var ctx    = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    var arrowW = 10
                    var tapeX  = arrowW
                    var tapeW  = width - arrowW
                    var cy     = height / 2
                    var ppu    = height / 40
                    var cur    = value
                    var fh     = Math.max(10, ScreenTools.defaultFontPixelHeight * 0.85)

                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "rgba(0,0,0,0.68)"
                    ctx.fillRect(tapeX, 0, tapeW, height)

                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.save()
                    ctx.beginPath(); ctx.rect(tapeX, 0, tapeW, height); ctx.clip()
                    ctx.strokeStyle  = "#00ff00"
                    ctx.fillStyle    = "#00ff00"
                    ctx.textAlign    = "left"
                    ctx.textBaseline = "middle"
                    for (var v = Math.floor(cur - 25); v <= Math.ceil(cur + 25); v++) {
                        var y = cy - (v - cur) * ppu
                        if (y < 2 || y > height - 2) continue
                        if (v % 10 === 0) {
                            ctx.font      = "bold " + Math.round(fh) + "px Arial"
                            ctx.lineWidth = 2.0
                            ctx.beginPath(); ctx.moveTo(tapeX, y); ctx.lineTo(tapeX + 14, y); ctx.stroke()
                            ctx.fillText(v.toFixed(0), tapeX + 16, y)
                        } else if (v % 5 === 0) {
                            ctx.lineWidth = 1.2
                            ctx.beginPath(); ctx.moveTo(tapeX, y); ctx.lineTo(tapeX + 7, y); ctx.stroke()
                        }
                    }
                    ctx.restore()

                    var boxH = fh * 2.0
                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "#000000"
                    ctx.beginPath(); ctx.rect(tapeX, cy - boxH/2, tapeW, boxH); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath(); ctx.rect(tapeX, cy - boxH/2, tapeW, boxH); ctx.stroke()

                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "#000000"
                    ctx.beginPath()
                    ctx.moveTo(tapeX, cy - 7); ctx.lineTo(0, cy); ctx.lineTo(tapeX, cy + 7)
                    ctx.closePath(); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath()
                    ctx.moveTo(tapeX, cy - 7); ctx.lineTo(0, cy); ctx.lineTo(tapeX, cy + 7)
                    ctx.closePath(); ctx.stroke()

                    ctx.fillStyle    = "#00ff00"
                    ctx.font         = "bold " + Math.round(fh * 1.35) + "px Arial"
                    ctx.textAlign    = "center"
                    ctx.textBaseline = "middle"
                    ctx.fillText(cur.toFixed(1), tapeX + tapeW / 2, cy)

                    ctx.fillStyle = "#00ff00"
                    ctx.font      = "bold " + Math.round(fh * 0.72) + "px Arial"
                    ctx.fillText("ALT m", tapeX + tapeW / 2, fh * 0.65)
                }
            }

            //-- Vertical speed tape (far right)
            Canvas {
                id:     vspeedTape
                anchors {
                    right:          parent.right
                    verticalCenter: parent.verticalCenter
                }
                width:  ScreenTools.defaultFontPixelWidth * 9
                height: parent.height * 0.6
                z:      6

                property real value: globals.activeVehicle ? globals.activeVehicle.climbRate.rawValue : 0
                onValueChanged:      requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    var ctx    = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    var arrowW = 8
                    var tapeX  = arrowW
                    var tapeW  = width - arrowW
                    var cy     = height / 2
                    var ppu    = height / 10     // ±5 m/s
                    var cur    = value
                    var fh     = Math.max(10, ScreenTools.defaultFontPixelHeight * 0.82)

                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "rgba(0,0,0,0.55)"
                    ctx.fillRect(tapeX, 0, tapeW, height)

                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.save()
                    ctx.beginPath(); ctx.rect(tapeX, 0, tapeW, height); ctx.clip()
                    ctx.strokeStyle  = "#00ff00"
                    ctx.fillStyle    = "#00ff00"
                    ctx.textAlign    = "left"
                    ctx.textBaseline = "middle"
                    for (var v = -6; v <= 6; v++) {
                        var y = cy - v * ppu
                        if (y < 2 || y > height - 2) continue
                        if (v % 2 === 0) {
                            ctx.font      = "bold " + Math.round(fh * 0.88) + "px Arial"
                            ctx.lineWidth = 2.0
                            ctx.beginPath(); ctx.moveTo(tapeX, y); ctx.lineTo(tapeX + 10, y); ctx.stroke()
                            ctx.fillText(v.toFixed(0), tapeX + 12, y)
                        } else {
                            ctx.lineWidth = 1.2
                            ctx.beginPath(); ctx.moveTo(tapeX, y); ctx.lineTo(tapeX + 5, y); ctx.stroke()
                        }
                    }
                    ctx.restore()

                    // Highlight bar
                    var barH = Math.min(Math.abs(cur) * ppu, cy - fh)
                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "rgba(0,255,0,0.45)"
                    ctx.fillRect(tapeX, cur >= 0 ? cy - barH : cy, tapeW, barH)

                    // Value box
                    var boxH = fh * 1.9
                    ctx.fillStyle = "#000000"
                    ctx.beginPath(); ctx.rect(tapeX, cy - boxH/2, tapeW, boxH); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath(); ctx.rect(tapeX, cy - boxH/2, tapeW, boxH); ctx.stroke()

                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "#000000"
                    ctx.beginPath()
                    ctx.moveTo(tapeX, cy - 6); ctx.lineTo(0, cy); ctx.lineTo(tapeX, cy + 6)
                    ctx.closePath(); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 7
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath()
                    ctx.moveTo(tapeX, cy - 6); ctx.lineTo(0, cy); ctx.lineTo(tapeX, cy + 6)
                    ctx.closePath(); ctx.stroke()

                    ctx.fillStyle    = "#00ff00"
                    ctx.font         = "bold " + Math.round(fh * 1.15) + "px Arial"
                    ctx.textAlign    = "center"
                    ctx.textBaseline = "middle"
                    ctx.fillText(cur.toFixed(1), tapeX + tapeW / 2, cy)

                    ctx.fillStyle = "#00ff00"
                    ctx.font      = "bold " + Math.round(fh * 0.68) + "px Arial"
                    ctx.fillText("VS",   tapeX + tapeW / 2, fh * 0.65)
                    ctx.fillText("m/s",  tapeX + tapeW / 2, height - fh * 0.65)
                }
            }

            //-- ARM / DISARMED status (top center)
            Text {
                anchors {
                    top:              parent.top
                    topMargin:        ScreenTools.defaultFontPixelHeight
                    horizontalCenter: parent.horizontalCenter
                }
                text:           globals.activeVehicle ? (globals.activeVehicle.armed ? "ARMED" : "DISARMED") : "---"
                color:          globals.activeVehicle ? (globals.activeVehicle.armed ? "#00ff00" : "#ff3300") : "white"
                font.pixelSize: ScreenTools.defaultFontPixelHeight * 1.5
                font.bold:      true
                z:              6
                style:          Text.Outline
                styleColor:     "black"
            }

            //-- HSI Compass Rose — full transparent circle (bottom center)
            Canvas {
                id: compassRose
                anchors {
                    bottom:           parent.bottom
                    bottomMargin:     ScreenTools.defaultFontPixelHeight
                    horizontalCenter: parent.horizontalCenter
                }

                // Canvas taller than wide: extra top strip holds the heading box
                property real _diam: Math.min(parent.width, parent.height) * 0.25
                property real _r:   _diam / 2
                property real _fh:  Math.max(7, _r * 0.115)
                property real _bh:  Math.round(_fh * 1.7)
                width:  _diam
                height: _diam + _bh + 8   // full circle + heading box above
                z:      6

                property real heading: globals.activeVehicle ? globals.activeVehicle.heading.rawValue : 0
                onHeadingChanged:      requestPaint()
                Component.onCompleted: requestPaint()

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 8

                    var r  = _r
                    var fh = _fh
                    var bh = _bh

                    var cx = width  / 2       // horizontal centre
                    var cy = bh + 8 + r       // circle centre: below heading box

                    // ── Heading box (top centre, black bg) ────────────────────
                    var bw = Math.round(fh * 3.8)
                    var bx = cx - bw / 2
                    var by = 0

                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "#000000"
                    ctx.beginPath(); ctx.rect(bx, by, bw, bh); ctx.fill()
                    ctx.beginPath(); ctx.rect(bx, by, bw, bh); ctx.stroke()

                    ctx.fillStyle    = "#00ff00"
                    ctx.font         = "bold " + Math.round(fh * 1.2) + "px Arial"
                    ctx.textAlign    = "center"
                    ctx.textBaseline = "middle"
                    ctx.fillText(heading.toFixed(0) + "°", cx, by + bh / 2)

                    // ── Rotating compass card ─────────────────────────────────
                    ctx.save()
                    ctx.translate(cx, cy)
                    ctx.rotate(-heading * Math.PI / 180)

                    // Dark fill inside circle (no glow on black fill)
                    ctx.shadowColor = "transparent"
                    ctx.fillStyle   = "rgba(0,0,0,0.68)"
                    ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.fill()
                    ctx.shadowColor = "#00ff00"
                    ctx.shadowBlur  = 8

                    // Full ring border
                    ctx.strokeStyle = "#00cc00"
                    ctx.lineWidth   = 2.0
                    ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.stroke()

                    // Tick marks every 5°
                    for (var deg = 0; deg < 360; deg += 5) {
                        var rad  = deg * Math.PI / 180
                        var sinD = Math.sin(rad)
                        var cosD = Math.cos(rad)
                        var is30 = (deg % 30 === 0)
                        var is10 = (deg % 10 === 0)
                        var tLen = is30 ? r * 0.20 : (is10 ? r * 0.13 : r * 0.07)
                        ctx.strokeStyle = "#00cc00"
                        ctx.lineWidth   = is30 ? 2.0 : (is10 ? 1.2 : 0.7)
                        ctx.beginPath()
                        ctx.moveTo(sinD * (r - tLen), -cosD * (r - tLen))
                        ctx.lineTo(sinD *  r,          -cosD *  r)
                        ctx.stroke()
                    }

                    // Labels every 30°
                    var labelR = r * 0.73
                    for (var d = 0; d < 360; d += 30) {
                        var a    = d * Math.PI / 180
                        var sinA = Math.sin(a)
                        var cosA = Math.cos(a)
                        var isCard = (d === 0 || d === 90 || d === 180 || d === 270)
                        var lbl
                        if      (d === 0)   lbl = "N"
                        else if (d === 90)  lbl = "E"
                        else if (d === 180) lbl = "S"
                        else if (d === 270) lbl = "W"
                        else                lbl = (d / 10).toFixed(0)

                        ctx.save()
                        ctx.translate(sinA * labelR, -cosA * labelR)
                        ctx.rotate(a)
                        ctx.fillStyle    = isCard ? "#00ff00" : "#00bb00"
                        ctx.font         = "bold " + Math.round(isCard ? fh * 1.25 : fh) + "px Arial"
                        ctx.textAlign    = "center"
                        ctx.textBaseline = "middle"
                        ctx.fillText(lbl, 0, 0)
                        ctx.restore()
                    }

                    // North triangle on ring
                    ctx.fillStyle = "#00ff00"
                    ctx.beginPath()
                    ctx.moveTo(0,          -(r - 1))
                    ctx.lineTo(-r * 0.04,  -(r * 0.82))
                    ctx.lineTo( r * 0.04,  -(r * 0.82))
                    ctx.closePath(); ctx.fill()

                    ctx.restore()   // end rotating card

                    // ── Fixed lubber line (heading box → ring top) ─────────────
                    ctx.strokeStyle = "#00ff00"
                    ctx.lineWidth   = 2.5
                    ctx.beginPath()
                    ctx.moveTo(cx, by + bh)
                    ctx.lineTo(cx, cy - r + 1)
                    ctx.stroke()

                    // ── Fixed aircraft symbol (yellow, centre) ─────────────────
                    var as = r * 0.22
                    ctx.strokeStyle = "yellow"
                    ctx.lineWidth   = 2.5

                    ctx.beginPath()                          // fuselage
                    ctx.moveTo(cx, cy - as * 1.1)
                    ctx.lineTo(cx, cy + as * 0.55)
                    ctx.stroke()

                    ctx.beginPath()                          // wings
                    ctx.moveTo(cx - as,        cy - as * 0.05)
                    ctx.lineTo(cx - as * 0.15, cy + as * 0.22)
                    ctx.lineTo(cx + as * 0.15, cy + as * 0.22)
                    ctx.lineTo(cx + as,        cy - as * 0.05)
                    ctx.stroke()

                    ctx.beginPath()                          // tail
                    ctx.moveTo(cx - as * 0.42, cy + as * 0.55)
                    ctx.lineTo(cx + as * 0.42, cy + as * 0.55)
                    ctx.stroke()
                }
            }
        }

        //-- Thermal Image
        Item {
            id:               thermalItem
            width:            height * QGroundControl.videoManager.thermalAspectRatio
            height:           _camera ? (_camera.thermalMode === MavlinkCameraControlInterface.THERMAL_FULL ? parent.height : (_camera.thermalMode === MavlinkCameraControlInterface.THERMAL_PIP ? ScreenTools.defaultFontPixelHeight * 12 : parent.height * _thermalHeightFactor)) : 0
            anchors.centerIn: parent
            visible:          QGroundControl.videoManager.hasThermal && _camera.thermalMode !== MavlinkCameraControlInterface.THERMAL_OFF

            function pipOrNot() {
                if(_camera) {
                    if(_camera.thermalMode === MavlinkCameraControlInterface.THERMAL_PIP) {
                        anchors.centerIn   = undefined
                        anchors.top        = parent.top
                        anchors.topMargin  = mainWindow.header.height + (ScreenTools.defaultFontPixelHeight * 0.5)
                        anchors.left       = parent.left
                        anchors.leftMargin = ScreenTools.defaultFontPixelWidth * 12
                    } else {
                        anchors.top        = undefined
                        anchors.topMargin  = undefined
                        anchors.left       = undefined
                        anchors.leftMargin = undefined
                        anchors.centerIn   = parent
                    }
                }
            }

            Connections {
                target: _camera
                function onThermalModeChanged() { thermalItem.pipOrNot() }
            }
            onVisibleChanged: { thermalItem.pipOrNot() }

            Loader {
                id:               thermalVideo
                anchors.fill:     parent
                opacity:          _camera ? (_camera.thermalMode === MavlinkCameraControlInterface.THERMAL_BLEND ? _camera.thermalOpacity / 100 : 1.0) : 0
                sourceComponent:  thermalOutputComponent
                onLoaded:         { if (item) item.objectName = "thermalVideo" }

                Component {
                    id: thermalOutputComponent
                    FlightDisplayViewVideoOutput {}
                }
            }
        }

        //-- Zoom
        PinchArea {
            id:             pinchZoom
            enabled:        _hasZoom
            anchors.fill:   parent
            onPinchStarted: pinchZoom.zoom = 0
            onPinchUpdated: {
                if(_hasZoom) {
                    var z = 0
                    if(pinch.scale < 1) {
                        z = Math.round(pinch.scale * -10)
                    } else {
                        z = Math.round(pinch.scale)
                    }
                    if(pinchZoom.zoom != z) {
                        _camera.stepZoom(z)
                    }
                }
            }
            property int zoom: 0
        }
    }
}