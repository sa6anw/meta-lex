SUMMARY = "Lyra framebuffer font and emoji renderer PoC"
DESCRIPTION = "Minimal framebuffer renderer using Fontconfig and FreeType for PicoCalc/Lyra."
HOMEPAGE = "https://github.com/SA6ANW"

LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://LICENSE;md5=cabbc5d921079bcad1162568976d6565"

DEPENDS = "freetype fontconfig"

SRC_URI = "file://lyra-term.c file://LICENSE"

S = "${UNPACKDIR}"

do_compile() {
    ${CC} ${CFLAGS} ${CPPFLAGS}         -I${STAGING_INCDIR}/freetype2         -o lyra-term-poc lyra-term.c         ${LDFLAGS} -lfontconfig -lfreetype
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${B}/lyra-term-poc ${D}${bindir}/lyra-term-poc
}

FILES:${PN} += "${bindir}/lyra-term-poc"
