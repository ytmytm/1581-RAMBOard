#!/bin/bash
# Build VICE with GTK3 from the cloned vice tree.
# Run from project root (1581-RAMBOard-FirstBank). See vice/BUILD-WSL2-GTK.md for deps.

set -e
cd "$(dirname "$0")/vice/vice"
if [ ! -f configure ]; then
    ./autogen.sh
fi
if [ ! -f Makefile ]; then
    ./configure --enable-gtk3ui --disable-pdf-docs
fi
make
