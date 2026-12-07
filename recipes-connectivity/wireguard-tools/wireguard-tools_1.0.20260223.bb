SUMMARY = "WireGuard userspace tools"
DESCRIPTION = "Userspace utilities for configuring WireGuard tunnels, including wg and wg-quick."
HOMEPAGE = "https://www.wireguard.com/"
SECTION = "net"
LICENSE = "GPL-2.0-only"

LIC_FILES_CHKSUM = "file://../COPYING;md5=b234ee4d69f5fce4486a80fdaf4a4263"

SRC_URI = "https://git.zx2c4.com/wireguard-tools/snapshot/wireguard-tools-${PV}.tar.xz;downloadfilename=wireguard-tools-${PV}.tar.xz"

SRC_URI[sha256sum] = "af459827b80bfd31b83b08077f4b5843acb7d18ad9a33a2ef532d3090f291fbf"

RDEPENDS:${PN} += "bash"

S = "${WORKDIR}/wireguard-tools-${PV}/src"

EXTRA_OEMAKE = "\
    PREFIX=${prefix} \
    BINDIR=${bindir} \
    LIBDIR=${libdir} \
    MANDIR=${mandir} \
    WITH_BASHCOMPLETION=no \
    WITH_SYSTEMDUNITS=no \
"

do_compile() {
    oe_runmake
}

do_install() {
    oe_runmake install \
        DESTDIR=${D} \
        PREFIX=${prefix} \
        BINDIR=${bindir} \
        LIBDIR=${libdir} \
        MANDIR=${mandir} \
        WITH_BASHCOMPLETION=no \
        WITH_SYSTEMDUNITS=no
}

FILES:${PN} += " \
    ${bindir}/wg \
    ${bindir}/wg-quick \
"
