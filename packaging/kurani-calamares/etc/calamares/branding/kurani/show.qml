import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    Slide {
        anchors.fill: parent
        Column {
            anchors.centerIn: parent
            spacing: 20
            Image {
                source: "kurani-logo.png"
                width: 160; height: 160
                fillMode: Image.PreserveAspectFit
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Text {
                text: qsTr("Obrigado por escolher o Kurani.")
                font.pixelSize: 22; font.bold: true
                color: "#14324a"
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }
}
