#!/usr/bin/env bash
# Runs install.sh against made-up downloads: curl, sudo, systemctl and kpackagetool6 are
# stand-ins on PATH, so nothing is fetched or installed. Checks that a download whose
# checksum is wrong or missing stops the script before anything runs as root.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FAILED=0

ASSET="framewidged-$(uname -m)-linux"
# install.sh asks for the channel (1: stable) and whether to install the service.
ANSWERS=$'1\nY\n'

mkdir -p "$WORK/bin" "$WORK/home" "$WORK/files"

# Serves $WORK/files/<last part of the URL>; the latest release is $FAKE_TAG.
cat > "$WORK/bin/curl" <<'EOF'
#!/usr/bin/env bash
out=/dev/stdout
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift ;;
        -*) ;;
        *) url="$1" ;;
    esac
    shift
done
case "$url" in
    */releases/latest) echo "\"tag_name\": \"$FAKE_TAG\"" > "$out" ;;
    */archive/*) cat "$FAKE_FILES/source.tar.gz" > "$out" ;;
    *) [ -f "$FAKE_FILES/${url##*/}" ] || exit 22
       cat "$FAKE_FILES/${url##*/}" > "$out" ;;
esac
EOF
printf '#!/bin/sh\necho "$@" >> "$FAKE_FILES/../root.log"\n' > "$WORK/bin/sudo"
printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/systemctl"
printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/kpackagetool6"
chmod +x "$WORK"/bin/*

mkdir -p "$WORK/src/FrameWidge-x"
cp -r "$REPO_ROOT/package" "$WORK/src/FrameWidge-x/"
mkdir -p "$WORK/src/FrameWidge-x/service"
cp -r "$REPO_ROOT/service/data" "$WORK/src/FrameWidge-x/service/"
tar -czf "$WORK/files/source.tar.gz" -C "$WORK/src" FrameWidge-x
echo "service" > "$WORK/files/$ASSET"

sums() { (cd "$WORK/files" && sha256sum "$ASSET" > SHA256SUMS); }

# run TAG: install.sh with a terminal (script), as from "curl | bash".
run() {
    : > "$WORK/root.log"
    printf '%s' "$ANSWERS" | env PATH="$WORK/bin:$PATH" HOME="$WORK/home" FAKE_TAG="$1" FAKE_FILES="$WORK/files" \
        script -qec "bash '$REPO_ROOT/install.sh'" /dev/null > "$WORK/out.log" 2>&1
}

# expect NAME installed|stopped STATUS TEXT: exit status, root commands and message fit.
expect() {
    local name="$1" want="$2" status="$3" text="$4" got=stopped
    [ -s "$WORK/root.log" ] && got=installed
    if [ "$got" = "$want" ] && grep -q "$text" "$WORK/out.log" && { [ "$status" -eq 0 ] || [ "$want" = stopped ]; }; then
        echo "ok: $name: $want"
        return
    fi
    echo "FAIL: $name: want $want with \"$text\", got $got, exit $status"
    tail -5 "$WORK/out.log"
    FAILED=1
}

if command -v framework_tool >/dev/null || [ -x /usr/local/lib/framewidge/framework_tool ]; then
    echo "skip: framework_tool is installed, its download is not reached"
else
    sums
    echo "not the pinned file" > "$WORK/files/framework_tool"
    run 9.0
    expect "framework_tool with a wrong checksum" stopped $? "framework_tool: wrong checksum"
fi

# From here on framework_tool counts as installed.
cp "$WORK/bin/kpackagetool6" "$WORK/bin/framework_tool"

sums
run 9.0
expect "right checksum" installed $? "FrameWidge installed"

echo "tampered" >> "$WORK/files/$ASSET"
run 9.0
expect "wrong checksum" stopped $? "framewidged.*wrong checksum"

rm "$WORK/files/SHA256SUMS"
run 9.0
expect "no checksums" stopped $? "SHA256SUMS"

run 1.4.1
expect "release from before the checksums" installed $? "no checksums"

if [[ $FAILED -eq 0 ]]; then
    echo "smoke_install: all checks passed"
else
    echo "smoke_install: FAILURES ABOVE"
fi
exit $FAILED
