#!/usr/bin/env python3
"""Write the donation QR codes for the site (site/assets/qr-{btc,xmr}.svg).

Needs segno (Debian: python3-segno). The QR codes carry payment URIs
(bitcoin:<addr>, monero:<addr>) so a scanning wallet fills in the address.
Change the addresses here and in site/index.html together.
"""
import os
import segno

BTC = "bc1q3jce90lcnz97jwen6tmtmp9memfp88qsqsqwpa"
XMR = "42ZTFYsEASdV4ekKHwr4j5JCRneGpwQS6FA1mThm7v32DPmhi3xaTwAfaX3xxdBHCG9rgcJaFFtyhjj5jP7FPFk75fsJcQE"

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "site", "assets")
for name, uri in (("btc", "bitcoin:" + BTC), ("xmr", "monero:" + XMR)):
    qr = segno.make(uri, error="m", micro=False)
    # Black on white with the standard 4-module quiet zone: scanners need the
    # light background, whatever the page colours are.
    qr.save(os.path.join(ASSETS, "qr-%s.svg" % name), scale=4, border=4,
            dark="#000000", light="#ffffff", xmldecl=False, svgns=True)
    print(name, qr.version, qr.error)
