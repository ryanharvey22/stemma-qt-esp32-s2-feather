#!/bin/sh
# Build qemu-system-xtensa with the ESP32-S2 machine.
# Source stays outside this repo. Host deps live in the micromamba env qemu-build.
set -e

QEMU_SRC="${QEMU_SRC:-$HOME/.local/src/qemu-esp32s2}"
QEMU_BIN="$QEMU_SRC/build/qemu-system-xtensa"

if [ ! -f "$QEMU_SRC/hw/xtensa/esp32s2.c" ]; then
    echo "missing ESP32-S2 QEMU tree at $QEMU_SRC" >&2
    echo "clone: git clone --depth 1 --branch esp-develop --recursive \\" >&2
    echo "  https://github.com/gjolly/qemu-esp32s2.git $QEMU_SRC" >&2
    exit 1
fi

export PATH="$HOME/.local/bin:$PATH"
if ! command -v micromamba >/dev/null 2>&1; then
    echo "missing micromamba; needed for the qemu-build env" >&2
    exit 1
fi

micromamba run -n qemu-build bash -lc "
    set -e
    export PKG_CONFIG_PATH=\"\$CONDA_PREFIX/lib/pkgconfig:\$CONDA_PREFIX/share/pkgconfig\"
    cd \"$QEMU_SRC\"
    mkdir -p build
    cd build
    if [ ! -f build.ninja ]; then
        ../configure --python=\"\$CONDA_PREFIX/bin/python3\" \\
            --target-list=xtensa-softmmu --enable-gcrypt \\
            --disable-docs --disable-gtk --disable-sdl --disable-vnc --disable-werror
    fi
    ninja qemu-system-xtensa
"

"$QEMU_BIN" -machine help | grep -q esp32s2
echo "built $QEMU_BIN"
