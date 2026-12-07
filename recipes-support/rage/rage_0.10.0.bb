
SUMMARY = "Rust implementation of the age encryption tool"
HOMEPAGE = "https://github.com/str4d/rage"
DESCRIPTION = "A simple, modern and secure file encryption tool"
LICENSE = "MIT & Apache-2.0"

LIC_FILES_CHKSUM = "file://LICENSE-MIT;md5=9ad31c9e06b5ef301cf820be17d82a7d"

SRC_URI = "git://github.com/str4d/rage.git;protocol=https;nobranch=1"
SRCREV = "v0.10.0"

S = "${WORKDIR}/git"

inherit cargo cargo-update-recipe-crates

include ${BPN}-crates.inc

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${B}/target/${RUST_TARGET_SYS}/release/rage ${D}${bindir}/rage
}

FILES:${PN} = "${bindir}/rage"

BBCLASSEXTEND = "native"
