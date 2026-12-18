#!/bin/sh
# Build all supported fenix 8 variants with the Connect IQ SDK.
# Override the SDK with CONNECTIQ_SDK=/path/to/sdk and the signing key with
# CONNECTIQ_DEVELOPER_KEY=/path/to/key.der.
set -eu
cd "$(dirname "$0")"

ROOT="$(cd .. && pwd)"
SDK_ROOT="${CONNECTIQ_SDK:-}"

# Newest installed SDK from the SDK Manager (macOS, Linux, Windows/Git Bash).
if [ -z "$SDK_ROOT" ]; then
    for d in \
        "$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks"/connectiq-sdk-* \
        "$HOME/.Garmin/ConnectIQ/Sdks"/connectiq-sdk-* \
        "${APPDATA:-/nonexistent}/Garmin/ConnectIQ/Sdks"/connectiq-sdk-*; do
        [ -d "$d" ] || continue
        if [ -z "$SDK_ROOT" ] || [ "$d" -nt "$SDK_ROOT" ]; then
            SDK_ROOT="$d"
        fi
    done
fi

if [ -z "$SDK_ROOT" ] || [ ! -x "$SDK_ROOT/bin/monkeyc" ]; then
    echo "Connect IQ SDK not found. Set CONNECTIQ_SDK to the SDK directory." >&2
    exit 1
fi

KEY="${CONNECTIQ_DEVELOPER_KEY:-$ROOT/garmin-core/developer_key.der}"
if [ ! -f "$KEY" ]; then
    echo "Developer key not found at $KEY (set CONNECTIQ_DEVELOPER_KEY)" >&2
    exit 1
fi

mkdir -p build
for d in fenix843mm fenix847mm fenix8pro47mm fenix8solar47mm fenix8solar51mm; do
    echo "== $d"
    "$SDK_ROOT/bin/monkeyc" -f monkey.jungle \
        -o "build/dot-matrix-$d.prg" \
        -y "$KEY" -d "$d"
done

echo "== build ok"
echo "Run one variant in the simulator with:"
echo "  \"$SDK_ROOT/bin/monkeydo\" build/dot-matrix-fenix847mm.prg fenix847mm"
