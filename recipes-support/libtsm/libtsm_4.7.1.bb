SUMMARY = "Terminal Emulator State Machine"
DESCRIPTION = "TSM is a state machine for DEC VT100-VT520 compatible terminal emulators."
HOMEPAGE = "https://github.com/kmscon/libtsm"
BUGTRACKER = "https://github.com/kmscon/libtsm/issues"

LICENSE = "MIT & LGPL-2.1-or-later"
LIC_FILES_CHKSUM = "file://COPYING;md5=69e8256cdc4e949f86fedf94b1b320b4"

DEPENDS = "xkeyboard-config libxkbcommon"

SRC_URI = "git://github.com/kmscon/libtsm.git;protocol=https;branch=main;tag=v${PV}"
SRCREV = "ef0a1a40c30d164913f413c47de5bbd8383a6daa"

S = "${WORKDIR}/git"

inherit meson pkgconfig

EXTRA_OEMESON += "-Dtests=false"

FILES:${PN} += "${libdir}/*.so.*"
FILES:${PN}-dev += "${libdir}/*.so"
