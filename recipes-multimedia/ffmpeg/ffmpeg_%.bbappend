# tyt streams YouTube over HTTPS straight into ffmpeg, which needs TLS.
PACKAGECONFIG:append = " drm openssl"

# Keep the suffix: lex already has 7.1.1-r0.tyt1 installed, and a suffix that
# sorts lower would make opkg treat this build as older.
PR:append = ".tyt1"
