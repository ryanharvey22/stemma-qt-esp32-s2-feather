#!/bin/sh
# Boot a 4 MB ESP32-S2 flash image. UART0 is the terminal.
# Quit: Ctrl-A, then X.
set -e

ROOT="$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"
QEMU="${QEMU:-$HOME/.local/src/qemu-esp32s2/build/qemu-system-xtensa}"
FLASH="${1:-$ROOT/build/flash.bin}"

if [ ! -x "$QEMU" ]; then
    echo "missing $QEMU" >&2
    echo "build it with: tools/build-qemu.sh" >&2
    exit 1
fi

if [ ! -f "$FLASH" ]; then
    echo "missing flash image $FLASH" >&2
    echo "pack a 4 MB image with the firmware at offset 0x1000" >&2
    exit 1
fi

exec "$QEMU" -M esp32s2 \
    -drive file="$FLASH",if=mtd,format=raw \
    -nographic -serial stdio -monitor none
