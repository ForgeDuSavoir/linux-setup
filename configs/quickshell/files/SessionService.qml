import Quickshell
import Quickshell.Io
import QtQuick

// One shared, bounded reader and action client. Notifications own attention,
// not this component. A logical active ID is not proof of desktop visibility.
Scope {
    id: service
    property var sessions: []
    property string activeId: ""
    readonly property string activeName: {
        const item = sessions.find(item => item.id === activeId);
        return item ? item.name : "none";
    }
    // Paint the last confirmed selection while a switch is in flight. This
    // cached UI value must never be used for notification acknowledgement.
    property string visualContext: "unknown"
    property string displayedContext: "unknown"
    property bool contextConfirmed: false
    property bool stale: true
    property string error: ""
    property int generation: 0
    property bool refreshPending: false
    property var notificationState: null
    property string navigationPhase: "idle"
    property string navigationTarget: ""
    property string navigationError: ""
    readonly property bool busy: actionProcess.running || navigationPhase !== "idle"
    readonly property string desktop: Quickshell.env("HOME") + "/.local/bin/session-desktop"
    signal updated()
    signal actionFinished(bool success, string message)
    signal stopConfirmation(string sessionId, int count, string token)

    Component.onCompleted: refresh()
    Timer { interval: 2000; running: true; repeat: true; onTriggered: service.refresh() }

    function refresh() {
        if (snapshot.running || actionProcess.running) {
            refreshPending = true;
            return;
        }
        refreshPending = false;
        snapshot.requestGeneration = generation;
        snapshot.running = true;
    }

    function validSource(source) {
        return source !== null && typeof source === "object" && !Array.isArray(source)
            && ((source.kind === "neutral" && Object.keys(source).length === 1)
                || (source.kind === "project" && Object.keys(source).length === 2
                    && typeof source.project_name === "string" && source.project_name.length > 0));
    }

    function acceptSnapshot(result) {
        if (!Array.isArray(result.sessions) || typeof result.context_confirmed !== "boolean"
                || typeof result.displayed_context !== "string")
            throw new Error("invalid session snapshot");
        const ids = new Set();
        if (result.sessions.length > 1024)
            throw new Error("session limit exceeded");
        for (const item of result.sessions) {
            if (typeof item.id !== "string" || ids.has(item.id)
                    || typeof item.name !== "string" || !validSource(item.source)
                    || !Number.isInteger(item.number) || item.number < 1)
                throw new Error("invalid session entry");
            ids.add(item.id);
        }
        const active = result.active_session_id || "";
        if (result.context_confirmed && result.displayed_context !== (active || "neutral"))
            throw new Error("inconsistent desktop confirmation");
        if (active && !result.sessions.some(item => item.id === active))
            throw new Error("unknown active session");
        // Keep delegates stable on unchanged polls instead of recreating all
        // buttons every two seconds. Preserve the complete session projection.
        const sameRows = sessions.length === result.sessions.length && sessions.every((item, index) => {
            const next = result.sessions[index];
            return item.id === next.id && item.name === next.name && JSON.stringify(item.source) === JSON.stringify(next.source)
                && item.number === next.number && item.lifecycle === next.lifecycle && item.active === next.active;
        });
        visualContext = result.context_confirmed ? result.displayed_context : "unknown";
        if (!sameRows)
            sessions = result.sessions;
        activeId = active;
        displayedContext = result.displayed_context;
        contextConfirmed = result.context_confirmed;
        stale = false;
        error = contextConfirmed ? "" : "Logical session and displayed desktop differ";
        updated();
    }

    function finishSnapshot(exitCode, requestGeneration, output, diagnostic) {
        if (requestGeneration === generation) {
            try {
                if (exitCode !== 0)
                    throw new Error(diagnostic.trim().split("\n")[0] || "Session service unavailable");
                acceptSnapshot(JSON.parse(output));
                service.continueNavigation();
            } catch (failure) {
                stale = true;
                contextConfirmed = false;
                error = navigationError || String(failure);
                navigationPhase = "idle";
                navigationTarget = "";
                navigationError = "";
            }
        }
        if (refreshPending)
            Qt.callLater(function() { service.refresh(); });
    }

    function invalidateContext() {
        generation++;
        contextConfirmed = false;
        stale = true;
        refresh();
    }

    function act(argumentsList) {
        if (busy)
            return;
        startAction(argumentsList);
    }

    // The same ordered rows and exact unread predicate as the session strip.
    function attentionTarget() {
        const pending = sessions.find(item => notificationState.hasUnread(item.id) === true);
        if (pending)
            return pending.id;
        if (!sessions.length)
            return "";
        const index = sessions.findIndex(item => item.id === activeId);
        return sessions[(index + 1) % sessions.length].id;
    }

    function nextAttention() {
        if (busy)
            return;
        navigationPhase = "choose";
        navigationTarget = "";
        navigationError = "";
        generation++;
        stale = true;
        contextConfirmed = false;
        error = "";
        refresh(); // Fresh status, or wait for an older read to exit; never a delay timer.
    }

    function continueNavigation() {
        if (navigationPhase === "choose") {
            if (stale || !contextConfirmed || !notificationState) {
                navigationPhase = "idle";
                error = error || "Cannot choose a session without confirmed context and notification state";
                return;
            }
            // Reconcile against this confirmed snapshot, not a stale painted selection.
            notificationState.synchronize();
            const target = attentionTarget();
            if (!target || target === activeId) {
                navigationPhase = "idle";
                return;
            }
            navigationTarget = target;
            navigationPhase = "confirm";
            startAction(["switch", target]);
        } else if (navigationPhase === "confirm") {
            const target = navigationTarget;
            const failure = navigationError;
            navigationPhase = "idle";
            navigationTarget = "";
            navigationError = "";
            if (failure)
                error = failure;
            else if (!contextConfirmed || displayedContext !== target)
                error = "Session navigation was not confirmed; no retry";
            // NotificationStore alone acknowledges actual confirmed visibility.
        }
    }

    function finishAction(exitCode, diagnostic) {
        const message = exitCode === 0 ? "" : diagnostic.trim().split("\n")[0] || "Session action failed";
        if (navigationPhase === "confirm")
            navigationError = message;
        service.error = message;
        service.actionFinished(exitCode === 0, message);
        Qt.callLater(function() { service.refresh(); });
    }

    function startAction(argumentsList) {
        generation++;
        contextConfirmed = false;
        stale = true;
        error = "";
        actionProcess.argumentsList = argumentsList;
        actionProcess.running = true;
    }

    Process {
        id: snapshot
        property int requestGeneration: 0
        command: [service.desktop, "status"]
        stdout: StdioCollector { id: snapshotOutput }
        stderr: StdioCollector { id: snapshotError }
        onExited: function(exitCode) {
            service.finishSnapshot(exitCode, requestGeneration, snapshotOutput.text, snapshotError.text);
        }
    }

    Process {
        id: actionProcess
        property var argumentsList: []
        command: [service.desktop].concat(argumentsList)
        stdout: StdioCollector { id: actionOutput }
        stderr: StdioCollector { id: actionError }
        onExited: function(exitCode) {
            if (exitCode === 0 && argumentsList[0] === "menu-stop" && argumentsList.length === 2) {
                try {
                    const reply = JSON.parse(actionOutput.text);
                    if (reply.confirmation !== undefined) {
                        if (reply.id !== argumentsList[1] || typeof reply.confirmation !== "string"
                            || !Number.isInteger(reply.count) || reply.count < 1)
                            throw new Error("Invalid stop confirmation");
                        service.stopConfirmation(reply.id, reply.count, reply.confirmation);
                        Qt.callLater(function() { service.refresh(); });
                        return;
                    }
                } catch (error) {
                    service.finishAction(1, String(error));
                    return;
                }
            }
            service.finishAction(exitCode, actionError.text);
        }
    }
}
