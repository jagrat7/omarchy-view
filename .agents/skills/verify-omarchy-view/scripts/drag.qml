import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import "modules/overview"
import "services"

Scope {
    TestEvent { id: events }
    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.name === Quickshell.env("TEST_SCREEN"))
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        OverviewWidget {
            id: view
            anchors.centerIn: parent
            panelWindow: panel
        }
        Component.onCompleted: GlobalStates.overviewOpen = true
        Timer {
            interval: 1200
            running: true
            function find(item, name) {
                if (item.visible && (item.objectName === name || (item.windowData?.class === name && item.toplevel)))
                    return item
                for (const child of item.children) {
                    const result = find(child, name)
                    if (result) return result
                }
                return null
            }
            onTriggered: {
                const src = find(view, Quickshell.env("TEST_SRC"))
                const dst = find(view, Quickshell.env("TEST_DST"))
                if (!src || !dst) {
                    console.error("Missing test previews")
                    Qt.quit()
                    return
                }
                const start = src.mapToItem(view, src.width/2, src.height/2)
                const end = dst.mapToItem(view, dst.width/2, dst.height * (Quickshell.env("ZONE") === "above" ? .15 : .85))
                console.log("drag",start,end)
                events.mousePress(view,start.x,start.y,Qt.LeftButton,Qt.NoModifier,10)
                for (let i=1; i<=16; i++)
                    events.mouseMove(view,start.x+(end.x-start.x)*i/16,start.y+(end.y-start.y)*i/16,20,Qt.LeftButton,Qt.NoModifier)
                console.log("hint",view.dropZone,view.dropTargetWindow === dst)
                const hint = find(view, "dropHint")
                if (!hint || !hint.grabToImage(image => {
                    image.saveToFile(Quickshell.env("PROOF") + "/hint.png")
                    events.mouseRelease(view,end.x,end.y,Qt.LeftButton,Qt.NoModifier,50)
                    finish.start()
                })) Qt.quit()
            }
        }
        Timer { id: finish; interval: 500; onTriggered: Qt.quit() }
    }
}
