.pragma library
.import org.kde.plasma.workspace.dbus as DBus

// The test-only interface of tests/fixtures/mock_backend.py (request log, reset).

var SERVICE = "io.github.shrippen.FrameWidge";
var OBJECT_PATH = "/io/github/shrippen/FrameWidge";
var MOCK_INTERFACE = "io.github.shrippen.FrameWidge.Mock";

// callback(ok, text)
function call(member, callback) {
    send({ service: SERVICE, path: OBJECT_PATH, iface: MOCK_INTERFACE, member: member, arguments: [] }, callback);
}

// SetConfig and SetPowerProfile fail with `message` until Reset().
function rejectSaves(message, callback) {
    send({ service: SERVICE, path: OBJECT_PATH, iface: MOCK_INTERFACE, member: "RejectSaves", arguments: [message], signature: "(s)" }, callback);
}

// SetConfig takes `ms` from now on, until Reset().
function delaySaves(ms, callback) {
    send({ service: SERVICE, path: OBJECT_PATH, iface: MOCK_INTERFACE, member: "DelaySaves", arguments: [ms], signature: "(i)" }, callback);
}

// The next calibration fails with `message` until Reset().
function failCalibration(message, callback) {
    send({ service: SERVICE, path: OBJECT_PATH, iface: MOCK_INTERFACE, member: "FailCalibration", arguments: [message], signature: "(s)" }, callback);
}

function send(message, callback) {
    var reply = DBus.SystemBus.asyncCall(message);
    function done() {
        var value = reply.value;
        callback(!reply.isError, reply.isError || value === undefined || value === null ? "" : String(value.value !== undefined ? value.value : value));
    }
    if (reply.isFinished) {
        done();
    } else {
        reply.finished.connect(done);
    }
}
