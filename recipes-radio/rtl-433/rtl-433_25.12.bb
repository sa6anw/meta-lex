
SUMMARY = "Generic data receiver for ISM band devices"
DESCRIPTION = "Decode radio transmissions using RTL-SDR"
HOMEPAGE = "https://github.com/merbanan/rtl_433"

LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://COPYING;md5=751419260aa954499f7abaabaa882bbe"

PV = "25.12"

SRC_URI = "git://github.com/merbanan/rtl_433.git;protocol=https;branch=master"
SRCREV = "ea7d504877df751a202432d47dbb0c425ab0a93c"

S = "${WORKDIR}/git"

inherit cmake pkgconfig

DEPENDS = " \
    rtl-sdr \
    libusb1 \
    openssl \
"

EXTRA_OECMAKE = " \
    -DENABLE_RTLSDR=ON \
    -DENABLE_SOAPYSDR=OFF \
    -DENABLE_OPENSSL=ON \
    -DBUILD_DOCUMENTATION=OFF \
    -DCMAKE_BUILD_TYPE=Release \
"

FILES:${PN} += "${datadir}/rtl_433"
