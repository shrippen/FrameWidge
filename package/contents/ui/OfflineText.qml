import QtQuick

// What the popup says when it cannot work with the service. OfflineHint.qml (System) and
// OfflineHintKante.qml (Kante) only draw it. `root` is the widget (main.qml).
QtObject {
    enum Reason { Unreachable, Outdated, NoTool }

    readonly property int reason: !root.serviceOnline ? OfflineText.Reason.Unreachable
                                : !root.serviceCurrent ? OfflineText.Reason.Outdated
                                : OfflineText.Reason.NoTool

    readonly property string title: {
        switch (reason) {
        case OfflineText.Reason.Unreachable: return i18n("Service Not Reachable");
        case OfflineText.Reason.Outdated: return i18n("Service Out of Date");
        default: return i18n("framework_tool Not Found");
        }
    }

    readonly property string text: {
        switch (reason) {
        case OfflineText.Reason.Unreachable:
            return i18n("The FrameWidge service (framewidged) is not running or not installed.\n\nInstall it with the command below, or start it if already installed.");
        case OfflineText.Reason.Outdated:
            return i18n("The installed service (framewidged %1) is older than this widget.\n\nUpdate it with the command below.", root.serviceVersion);
        default:
            return i18n("The service is running but cannot find framework_tool.\nCheck the service logs for details.");
        }
    }

    // install.sh installs and updates.
    readonly property bool showInstall: reason !== OfflineText.Reason.NoTool
    readonly property string installLabel: reason === OfflineText.Reason.Outdated ? i18n("Update:") : i18n("Install:")
    readonly property string installCommand: "curl -fsSL https://raw.githubusercontent.com/shrippen/FrameWidge/main/install.sh | bash"

    readonly property bool showStart: reason === OfflineText.Reason.Unreachable
    readonly property string startLabel: i18n("Already installed? Start the service:")
    readonly property string startCommand: "sudo systemctl enable --now framewidged"
}
