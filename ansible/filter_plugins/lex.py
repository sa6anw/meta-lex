import re


def lex_iwd_name(ssid):
    """iwd's file name for an SSID: as is if simple, else '=' + hex."""
    if re.fullmatch(r"[A-Za-z0-9_ -]+", ssid):
        return ssid
    return "=" + ssid.encode("utf-8").hex()


class FilterModule:
    def filters(self):
        return {"lex_iwd_name": lex_iwd_name}
