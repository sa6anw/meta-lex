
SUMMARY = "YubiKey plugin for age clients"
HOMEPAGE = "https://github.com/str4d/age-plugin-yubikey"
DESCRIPTION = "An age plugin supporting YubiKeys and PIV hardware tokens"

LICENSE = "MIT | Apache-2.0"
LIC_FILES_CHKSUM = "file://LICENSE-MIT;md5=e75feb62d3e870154f1924e945e8cb58"

SRC_URI = "git://github.com/str4d/age-plugin-yubikey.git;protocol=https;nobranch=1"
SRCREV = "9329e31dd3d0819d5d7b739aef59e455e10fcfa1"

S = "${WORKDIR}/git"

inherit cargo cargo-update-recipe-crates pkgconfig

DEPENDS += "pcsc-lite"

RDEPENDS:${PN} += "pcsc-lite ccid"

FILES:${PN} += "${bindir}/age-plugin-yubikey"

include ${BPN}-crates.inc