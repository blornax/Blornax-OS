#!/usr/bin/env python3
"""Generate BlornaxOS branding from branding/ghost.bits (no dependencies).

Writes:
  config/includes.chroot/usr/share/blornaxos/fastfetch-logo.txt   ($1 block, $2 shadow)
  branding/wallpaper.svg   1920x1080, render to PNG with branding/render-png.sh
  branding/splash.svg      640x480 boot menu background (live-build renders it)
  site/assets/ghost.svg    site logo and favicon
  branding/avatar.svg      account picture (GNOME lock/login screen)
  branding/gdm-logo.svg    logo under the GDM login box

The 3D look is "ANSI Shadow": every filled cell casts a shadow one cell
down-right, drawn with double box-drawing lines.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

# box char <-> (up, down, left, right) connections
CH = {(1,1,0,0):"║",(0,0,1,1):"═",(0,1,1,0):"╗",(0,1,0,1):"╔",(1,0,1,0):"╝",(1,0,0,1):"╚",
      (1,1,1,0):"╣",(1,1,0,1):"╠",(0,1,1,1):"╦",(1,0,1,1):"╩",(1,1,1,1):"╬"}
ENDS = {(0,1,0,0):"╗",(1,0,0,0):"╝",(0,0,0,1):"╚",(0,0,1,0):"═",(0,0,0,0):"═"}
CONN = {v:k for k,v in CH.items()}

def shadow(rows):
    W = max(map(len, rows)) + 2; H = len(rows) + 1
    g = [[c == "#" for c in r.ljust(W)] for r in rows] + [[False] * W]
    F = lambda r, c: 0 <= r < H and 0 <= c < W and g[r][c]
    S = {(r+1, c+1) for r in range(H) for c in range(W) if F(r, c)}
    S = {p for p in S if not F(*p)}
    s = lambda r, c: int((r, c) in S)
    out = []
    for r in range(H):
        line = ""
        for c in range(W):
            if F(r, c): line += "█"
            elif s(r, c):
                k = (s(r-1, c), s(r+1, c), s(r, c-1), s(r, c+1))
                line += CH.get(k) or ENDS[k]
            else: line += " "
        out.append(line.rstrip())
    while out and not out[-1].strip(): out.pop()
    return out

# "BLORNAXOS" in the figlet "ANSI Shadow" font
FONT = {
'B':["██████╗ ","██╔══██╗","██████╔╝","██╔══██╗","██████╔╝","╚═════╝ "],
'L':["██╗     ","██║     ","██║     ","██║     ","███████╗","╚══════╝"],
'O':[" ██████╗ ","██╔═══██╗","██║   ██║","██║   ██║","╚██████╔╝"," ╚═════╝ "],
'R':["██████╗ ","██╔══██╗","██████╔╝","██╔══██╗","██║  ██║","╚═╝  ╚═╝"],
'N':["███╗   ██╗","████╗  ██║","██╔██╗ ██║","██║╚██╗██║","██║ ╚████║","╚═╝  ╚═══╝"],
'A':[" █████╗ ","██╔══██╗","███████║","██╔══██║","██║  ██║","╚═╝  ╚═╝"],
'X':["██╗  ██╗","╚██╗██╔╝"," ╚███╔╝ "," ██╔██╗ ","██╔╝ ██╗","╚═╝  ╚═╝"],
'S':["███████╗","██╔════╝","███████╗","╚════██║","███████║","╚══════╝"],
}
def word(text):
    return ["".join(FONT[ch][i] for ch in text).rstrip() for i in range(6)]

def fastfetch(lines):
    out = []
    for line in lines:
        s = ""; cur = None
        for ch in line:
            if ch != " ":
                k = 1 if ch == "█" else 2
                if k != cur: s += "$%d" % k; cur = k
            s += ch
        out.append(s)
    return "\n".join(out) + "\n"

def svg_art(lines, x0, y0, cw, ch, block="#f2f2f2", shade="#8c8c8c"):
    """Blocks as rects, shadow glyphs as double lines; no font needed."""
    rects, paths = [], []
    d = cw * 0.2; sw = max(cw * 0.16, 0.7)
    for r, line in enumerate(lines):
        for c, g in enumerate(line):
            x = x0 + c * cw; y = y0 + r * ch
            if g == "█":
                # one rect per horizontal run, so no seams between cells
                if c == 0 or line[c-1] != "█":
                    n = len(line[c:]) - len(line[c:].lstrip("█"))
                    rects.append('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f"/>' % (x, y, n * cw, ch + .5))
            elif g in CONN:
                u, dn, l, rt = CONN[g]; cx = x + cw / 2; cy = y + ch / 2
                if u or dn:
                    y1 = y if u else cy - d; y2 = y + ch if dn else cy + d
                    for o in (-d, d):
                        paths.append("M%.2f %.2fV%.2f" % (cx + o, y1, y2))
                if l or rt:
                    x1 = x if l else cx - d; x2 = x + cw if rt else cx + d
                    for o in (-d, d):
                        paths.append("M%.2f %.2fH%.2f" % (x1, cy + o, x2))
    return ('<g fill="%s" shape-rendering="crispEdges">%s</g>\n<path fill="none" stroke="%s" stroke-width="%.2f" d="%s"/>\n'
            % (block, "".join(rects), shade, sw, "".join(paths)))

def size(lines, cw, ch):
    return max(map(len, lines)) * cw, len(lines) * ch

def main():
    ghost = shadow(open(os.path.join(HERE, "ghost.bits")).read().rstrip("\n").split("\n"))
    name = word("BLORNAXOS")

    ff = os.path.join(ROOT, "config/includes.chroot/usr/share/blornaxos/fastfetch-logo.txt")
    os.makedirs(os.path.dirname(ff), exist_ok=True)
    open(ff, "w").write(fastfetch(ghost))

    # Wallpaper: ghost above the name, centred.
    W, H = 1920, 1080
    gw, gh = size(ghost, 13, 26); nw, nh = size(name, 10, 20)
    top = (H - (gh + 60 + nh)) / 2
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (W, H, W, H),
           '<rect width="%d" height="%d" fill="#000"/>' % (W, H),
           svg_art(ghost, (W - gw) / 2, top, 13, 26),
           svg_art(name, (W - nw) / 2, top + gh + 60, 10, 20), "</svg>\n"]
    open(os.path.join(HERE, "wallpaper.svg"), "w").write("\n".join(svg))

    # Boot splash: syslinux draws its menu from ~y=190, GRUB from 52%, so the
    # art stays in the top band: small ghost left of the name.
    W, H = 640, 480
    gcw, gch = 3, 6; ncw, nch = 5, 10
    gw, gh = size(ghost, gcw, gch); nw, nh = size(name, ncw, nch)
    x = (W - (gw + 24 + nw)) / 2; y = 16
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (W, H, W, H),
           '<rect width="%d" height="%d" fill="#000"/>' % (W, H),
           svg_art(ghost, x, y, gcw, gch),
           svg_art(name, x + gw + 24, y + (gh - nh) / 2, ncw, nch), "</svg>\n"]
    open(os.path.join(HERE, "splash.svg"), "w").write("\n".join(svg))

    # Site logo / favicon: the ghost alone, transparent background.
    cw, ch = 4, 8
    gw, gh = size(ghost, cw, ch)
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (gw, gh, gw, gh),
           svg_art(ghost, 0, 0, cw, ch), "</svg>\n"]
    site = os.path.join(ROOT, "site/assets/ghost.svg")
    if os.path.isdir(os.path.dirname(site)):
        open(site, "w").write("\n".join(svg))

    # Account picture (GNOME lock/login screen, shown in a circle): the ghost
    # centred on a black square.
    S = 256; cw, ch = 4, 8
    gw, gh = size(ghost, cw, ch)
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (S, S, S, S),
           '<rect width="%d" height="%d" fill="#000"/>' % (S, S),
           svg_art(ghost, (S - gw) / 2, (S - gh) / 2 + 4, cw, ch), "</svg>\n"]
    open(os.path.join(HERE, "avatar.svg"), "w").write("\n".join(svg))

    # GDM logo under the login box: small ghost left of the name, transparent.
    gcw, gch = 2.6, 5.2; ncw, nch = 4, 8
    gw, gh = size(ghost, gcw, gch); nw, nh = size(name, ncw, nch)
    W = int(gw + 20 + nw) + 2; H = int(gh) + 2
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (W, H, W, H),
           svg_art(ghost, 0, 0, gcw, gch),
           svg_art(name, gw + 20, (gh - nh) / 2, ncw, nch), "</svg>\n"]
    open(os.path.join(HERE, "gdm-logo.svg"), "w").write("\n".join(svg))

if __name__ == "__main__":
    main()
