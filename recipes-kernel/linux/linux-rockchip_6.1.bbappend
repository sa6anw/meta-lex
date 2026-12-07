FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

# Calculinux's bbappend assigns SRC_URI with "=", and kernel-yocto merges
# fragments in SRC_URI order. :append keeps this fragment last, whatever the
# layer order, so it overrides Calculinux's "is not set" lines.
SRC_URI:append = " file://lex-usb-ethernet.cfg"
