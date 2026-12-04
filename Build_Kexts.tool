#!/bin/bash
#
# Build_Kexts.tool
# Builds itlwm.kext and AirportItlwm.kext (Sequoia + Tahoe) in Release.
# Output: <project>/build/Release/
#
#   itlwm.kext                          -> build/Release/itlwm.kext
#   AirportItlwm.kext (Sequoia)         -> build/Release/Sequoia/AirportItlwm.kext
#   AirportItlwm.kext (Tahoe)           -> build/Release/Tahoe/AirportItlwm.kext
#
# Usage: double-click in Finder, or from Terminal:
#   ./Build_Kexts.tool              build all
#   ./Build_Kexts.tool airport      build AirportItlwm Sequoia + Tahoe
#   ./Build_Kexts.tool sequoia tahoe  (options can be combined)
#   ./Build_Kexts.tool itlwm        build only itlwm.kext
#   ./Build_Kexts.tool sequoia      build only AirportItlwm-Sequoia
#   ./Build_Kexts.tool tahoe        build only AirportItlwm-Tahoe
#   ./Build_Kexts.tool clean        remove build/ (keeps MacKernelSDK)
#

# Project root = folder containing this script
cd "$(dirname "$0")" || exit 1
PROJECT_DIR="$(pwd)"

CONFIGURATION="Release"
BUILD_DIR="$PROJECT_DIR/build"
PRODUCTS_DIR="$BUILD_DIR/$CONFIGURATION"
LOG_DIR="$BUILD_DIR/logs"

# Same MacKernelSDK commit as .github/workflows/main.yml
SDK_REPO="https://github.com/acidanthera/MacKernelSDK.git"
SDK_REF="3f750085caa17ec3a7880f11c11bf4f48cd6a164"

echo "==============================================="
echo "  itlwm - Build Kexts ($CONFIGURATION)"
echo "==============================================="
echo "Project: $PROJECT_DIR"
echo ""

# ---------- Checks ----------
if [ ! -d "$PROJECT_DIR/itlwm.xcodeproj" ]; then
    echo "ERROR: itlwm.xcodeproj not found next to this script."
    exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "ERROR: xcodebuild not available. Install Xcode and run:"
    echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
    exit 1
fi
xcodebuild -version | head -1

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: python3 is required (firmware generation, scripts/fw_gen.sh)."
    exit 1
fi

# ---------- Arguments ----------
SCHEMES=""
add_scheme() {
    case " $SCHEMES " in
        *" $1 "*) ;;                      # already added
        *) SCHEMES="$SCHEMES $1" ;;
    esac
}

[ $# -eq 0 ] && set -- all
for ARG in "$@"; do
    case "$ARG" in
        all)     add_scheme itlwm; add_scheme AirportItlwm-Sequoia; add_scheme AirportItlwm-Tahoe ;;
        airport) add_scheme AirportItlwm-Sequoia; add_scheme AirportItlwm-Tahoe ;;
        itlwm)   add_scheme itlwm ;;
        sequoia) add_scheme AirportItlwm-Sequoia ;;
        tahoe)   add_scheme AirportItlwm-Tahoe ;;
        clean)
            echo "Removing $BUILD_DIR"
            rm -rf "$BUILD_DIR"
            echo "Done."
            exit 0
            ;;
        *)
            echo "Unknown option: $ARG"
            echo "Usage: $0 [all|airport|itlwm|sequoia|tahoe|clean] ..."
            exit 1
            ;;
    esac
done

# ---------- MacKernelSDK ----------
if [ ! -f "$PROJECT_DIR/MacKernelSDK/Library/x86_64/libkmod.a" ]; then
    echo ""
    echo "MacKernelSDK not found, cloning..."
    rm -rf "$PROJECT_DIR/MacKernelSDK"
    if ! git clone --quiet "$SDK_REPO" "$PROJECT_DIR/MacKernelSDK"; then
        echo "ERROR: cannot clone MacKernelSDK."
        exit 1
    fi
    git -C "$PROJECT_DIR/MacKernelSDK" checkout --quiet "$SDK_REF" || {
        echo "ERROR: cannot checkout MacKernelSDK $SDK_REF"
        exit 1
    }
    echo "MacKernelSDK ready ($SDK_REF)"
fi

# ---------- Build ----------
mkdir -p "$LOG_DIR"

if git -C "$PROJECT_DIR" rev-parse --short HEAD >/dev/null 2>&1; then
    GIT_COMMIT="_$(git -C "$PROJECT_DIR" rev-parse --short HEAD)"
else
    GIT_COMMIT=""
fi

FAILED=""
for SCHEME in $SCHEMES; do
    LOG="$LOG_DIR/$SCHEME.log"

    # Remove the previous product so a failed build never leaves an old kext behind
    case "$SCHEME" in
        itlwm)                rm -rf "$PRODUCTS_DIR/itlwm.kext" ;;
        AirportItlwm-Sequoia) rm -rf "$PRODUCTS_DIR/Sequoia/AirportItlwm.kext" ;;
        AirportItlwm-Tahoe)   rm -rf "$PRODUCTS_DIR/Tahoe/AirportItlwm.kext" ;;
    esac

    echo ""
    echo "-----------------------------------------------"
    echo "Building $SCHEME ..."
    echo "-----------------------------------------------"
    if xcodebuild -project itlwm.xcodeproj \
        -scheme "$SCHEME" \
        -configuration "$CONFIGURATION" \
        ARCHS=x86_64 \
        SYMROOT="$BUILD_DIR" \
        OBJROOT="$BUILD_DIR/obj" \
        CODE_SIGNING_ALLOWED=NO \
        GIT_COMMIT="$GIT_COMMIT" \
        build > "$LOG" 2>&1; then
        echo "OK: $SCHEME"
    else
        echo "FAILED: $SCHEME  (log: $LOG)"
        echo "--- last 40 lines ---"
        tail -40 "$LOG"
        FAILED="$FAILED $SCHEME"
    fi
done

# ---------- Result ----------
echo ""
echo "==============================================="
echo "  Products in build/$CONFIGURATION"
echo "==============================================="
[ -d "$PRODUCTS_DIR/itlwm.kext" ]                && echo "  itlwm.kext"
[ -d "$PRODUCTS_DIR/Sequoia/AirportItlwm.kext" ] && echo "  Sequoia/AirportItlwm.kext"
[ -d "$PRODUCTS_DIR/Tahoe/AirportItlwm.kext" ]   && echo "  Tahoe/AirportItlwm.kext"

if [ -n "$FAILED" ]; then
    echo ""
    echo "Build failed for:$FAILED"
    echo "Logs: $LOG_DIR"
    exit 1
fi

echo ""
echo "Build completed."
[ -d "$PRODUCTS_DIR" ] && open "$PRODUCTS_DIR"
exit 0
