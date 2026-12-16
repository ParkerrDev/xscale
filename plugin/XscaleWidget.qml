import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui

// xscale in the bar: its state at a glance, and setup or its status on a click.
// Adding or enabling the widget changes nothing: setup asks in a terminal first.
BarWidget {
  id: root
  moduleName: "io.github.parkerrdev.xscale"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string control: decodeURIComponent(String(Qt.resolvedUrl("control")).replace(/^file:\/\//, ""))
  // setup, repair, relogin or ready
  property string mode: "ready"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: probe
    command: [root.control, "state"]
    stdout: StdioCollector {
      onStreamFinished: {
        const value = text.trim()
        if (["setup", "repair", "relogin", "ready"].indexOf(value) >= 0) root.mode = value
      }
    }
  }

  // pacman and Hyprland change under the widget (an update, a login), so look
  // again now and then, and soon after a click
  Timer {
    interval: 60000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!probe.running) probe.running = true
  }
  Timer {
    id: refresh
    interval: 3000
    onTriggered: if (!probe.running) probe.running = true
  }

  function activate(statusOnly) {
    const action = !statusOnly && (root.mode === "setup" || root.mode === "repair") ? "setup" : "status"
    Commons.Util.execArgv(["omarchy-launch-floating-terminal-with-presentation", Commons.Util.shellQuote(root.control) + " " + action])
    refresh.restart()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0452}"
    active: root.mode === "repair"
    dimmed: root.mode === "setup" || root.mode === "relogin"
    tooltipText: strings.t("tooltip." + root.mode)
    onPressed: function(mouseButton) { root.activate(mouseButton === Qt.RightButton) }
  }
}
