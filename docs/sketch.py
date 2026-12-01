import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager as fm
from matplotlib.patches import Rectangle, FancyBboxPatch, Circle

for f in ["/usr/share/fonts/truetype/google-fonts/ofl/comicrelief/ComicRelief-Regular.ttf",
          "/usr/share/fonts/truetype/google-fonts/ofl/comicrelief/ComicRelief-Bold.ttf"]:
    fm.fontManager.addfont(f)

plt.xkcd(scale=0.8, length=120, randomness=2)
plt.rcParams["font.family"] = "Comic Relief"
plt.rcParams["path.effects"] = []   # no white halo around lines

INK = "#222222"
NOTE = "#1f5fbf"      # blue pencil for notes
STN = {"0": "#e04040", "1": "#3a9a3a", "2": "#3060d0", "3": "#e0a020"}

fig = plt.figure(figsize=(16, 12.5), dpi=150)
fig.patch.set_facecolor("#fbfaf4")

fig.text(0.5, 0.975, "RailFlow - screen sketch (not to scale, plan only)",
         ha="center", va="top", fontsize=22, weight="bold", color=INK)
fig.text(0.5, 0.948, "CPE222 Group 5 SpaceDragon  |  640 x 480 VGA  |  blue = notes",
         ha="center", va="top", fontsize=13, color=NOTE)


def screen(ax, title):
    ax.set_xlim(-4, 644); ax.set_ylim(484, -4)
    ax.set_aspect("equal"); ax.axis("off")
    ax.add_patch(Rectangle((0, 0), 640, 480, fill=False, lw=2.5, ec=INK))
    ax.set_title(title, fontsize=15, weight="bold", color=INK, pad=6)


def box(ax, x, y, w, h, **kw):
    kw.setdefault("fill", False); kw.setdefault("lw", 1.6); kw.setdefault("ec", INK)
    ax.add_patch(Rectangle((x, y), w, h, **kw))


def heart(ax, x, y, s=9, crossed=False):
    ax.text(x, y, "♥", fontsize=s * 1.6, ha="center", va="center",
            color="#d03030", family="DejaVu Sans")
    if crossed:
        ax.text(x, y + 22, "X", fontsize=s, ha="center", va="center", color=INK)


# ------------------------------------------------------------------ PLAY
ax = fig.add_axes([0.13, 0.385, 0.62, 0.465])
screen(ax, "")
ax.text(320, 500, "PLAY screen (level 4)", ha="center", va="top", fontsize=15, weight="bold", color=INK)

# HUD bar
box(ax, 0, 0, 640, 64, fc="#eeeeee", fill=True)
ax.plot([0, 640], [64, 64], color=INK, lw=2)
for x, lab, val in [(66, "LEVEL", "4"), (130, "TIME", "58"), (194, "LEFT", "7")]:
    ax.text(x, 20, lab, fontsize=8, color="#666666")
    ax.text(x, 46, val, fontsize=15, weight="bold", color=INK)
heart(ax, 280, 26); heart(ax, 306, 26); heart(ax, 332, 26)
ax.text(306, 54, "x  .  .", fontsize=8, ha="center", color=INK)
ax.text(420, 34, "NEXT", fontsize=8, color="#666666")
box(ax, 468, 14, 62, 34); box(ax, 540, 14, 62, 34)
ax.add_patch(FancyBboxPatch((480, 22), 38, 18, boxstyle="round,pad=2", fc=STN["2"], ec=INK))
ax.add_patch(FancyBboxPatch((552, 22), 38, 18, boxstyle="round,pad=2", fc=STN["0"], ec=INK))

# track field from the real level-4 map
MAP = """..T.....T...........
............F------1
............|.......
E-----P----MP------0
......|....|........
.T....|....|....T...
......L--M-P--P----2
....H....|....|.....
.........|....|..T..
E--------P----M----3""".split("\n")
TR = set("-|EPMFL0123")
def c(col, row):
    return col * 32 + 16, 64 + row * 32 + 16
for r, line in enumerate(MAP):
    for k, ch in enumerate(line):
        if ch not in TR:
            if ch == "T":
                x, y = c(k, r); ax.add_patch(Circle((x, y), 9, fill=False, ec="#5a8a3a", lw=1.4))
            if ch == "H":
                x, y = c(k, r); box(ax, x - 10, y - 8, 20, 16, ec="#8a6a3a")
            continue
        if k + 1 < 20 and line[k + 1] in TR and ch != "|" and line[k + 1] not in "|E" and ch not in "0123":
            (x1, y1), (x2, y2) = c(k, r), c(k + 1, r)
            ax.plot([x1, x2], [y1, y2], color=INK, lw=2.2)
        if r + 1 < len(MAP):
            b = MAP[r + 1][k]
            if b in TR and ch not in "-E0123" and b not in "-E0123":
                (x1, y1), (x2, y2) = c(k, r), c(k, r + 1)
                ax.plot([x1, x2], [y1, y2], color=INK, lw=2.2)
        if ch in "0123":
            x, y = c(k, r)
            box(ax, x - 14, y - 13, 28, 26, fc=STN[ch], fill=True, alpha=.85)
            ax.text(x, y, ch, ha="center", va="center", fontsize=10, weight="bold", color="white")
        if ch in "PM":
            x, y = c(k, r); ax.add_patch(Circle((x, y), 4, fc=INK, ec=INK))

# entry gate on E0 (row 3)
gx, gy = c(0, 3)
ax.plot([gx + 10, gx + 10], [gy - 14, gy + 14], color="#d03030", lw=4)
# trains (coloured = destination)
for (col, row, s) in [(3, 3, "2"), (5, 9, "1"), (13, 1, "1")]:
    x, y = c(col, row)
    ax.add_patch(FancyBboxPatch((x - 13, y - 8), 26, 16, boxstyle="round,pad=2", fc=STN[s], ec=INK, lw=1.4))
# cursor on point P1 (col 12 row 3), live branch glows
x, y = c(12, 3)
box(ax, x - 18, y - 18, 36, 36, ec="#e0a000", lw=2.5, ls="--")
ax.plot([x, x], [y, y - 40], color="#ffd000", lw=6, alpha=.8)

# callouts (outside the screen)
def note(txt, xy, xytext, ha="left"):
    ax.annotate(txt, xy=xy, xytext=xytext, textcoords="data", fontsize=11, color=NOTE,
                ha=ha, va="center", annotation_clip=False,
                arrowprops=dict(arrowstyle="->", color=NOTE, lw=1.4))
note("HUD bar (64 px):\nlevel, time left,\ntrains left", (100, 30), (-40, 30), ha="right")
note("3 hearts, X marks under: wrong trains (every 3rd = -1 heart)", (306, 58), (300, -38), ha="center")
note("NEXT: colour of the\nnext 2 trains", (535, 30), (690, 20))
note("entry gate (L4, L6, L7)\nBTNC lets train in", (gx + 10, gy), (-40, 150), ha="right")
note("train = colour of\nits station", c(3, 3), (-40, 300), ha="right")
note("cursor on a point:\nlive branch glows yellow\nBTNC = switch", (x, y - 20), (690, 140))
note("stations at the edge\n(colour + number)", c(19, 6), (690, 270))
note("20 x 13 tiles, 32 px each", (320, 470), (690, 440))
note("trees / house =\ndecoration only", c(4, 7), (-40, 420), ha="right")

# ------------------------------------------------------------------ small screens
W, H, Y = 0.215, 0.27, 0.06
def small(i, title):
    a = fig.add_axes([0.025 + i * 0.245, Y, W, H]); screen(a, title); return a

a = small(0, "1. MENU")
a.text(320, 120, "RAILFLOW", ha="center", fontsize=24, weight="bold", color=INK)
a.text(320, 225, "LEVEL < 1 >", ha="center", fontsize=13, color=INK)
a.text(320, 268, "BEST 001250", ha="center", fontsize=11, color="#b08000")
for i, t in enumerate(["BTNL BTNR select", "BTNC start", "SW15 speed x2", "SW14 pause"]):
    a.text(320, 315 + i * 30, t, ha="center", fontsize=9, color="#666666")

a = small(1, "2. RULES (before level 1)")
a.text(320, 50, "HOW TO PLAY", ha="center", fontsize=15, weight="bold", color=INK)
for i, t in enumerate(["send each train to the", "station of the same colour",
                       "arrows: move cursor", "BTNC: switch point",
                       "right +100  wrong -50", "lose heart: crash /",
                       "3rd wrong / time up", "no hearts = GAME OVER"]):
    a.text(320, 105 + i * 38, t, ha="center", fontsize=9, color=INK)
a.text(320, 440, "PRESS BTNC TO START", ha="center", fontsize=9, color=NOTE)

a = small(2, "3. PAUSE / COUNTDOWN")
for yy in range(80, 480, 50):
    a.plot([20, 620], [yy, yy + 20], color="#bbbbbb", lw=1)
box(a, 140, 150, 360, 180, fc="#fbfaf4", fill=True, lw=2)
a.text(320, 205, "PAUSED", ha="center", fontsize=20, weight="bold", color=INK)
a.text(320, 260, "SW14 down to resume", ha="center", fontsize=9, color=INK)
a.text(320, 295, "BTND menu", ha="center", fontsize=9, color="#666666")
a.text(320, 400, "then  3 ... 2 ... 1  and play", ha="center", fontsize=10, color=NOTE)

a = small(3, "4. END pop-up")
for yy in range(80, 480, 50):
    a.plot([20, 620], [yy, yy + 20], color="#bbbbbb", lw=1)
box(a, 110, 140, 420, 200, fc="#fbfaf4", fill=True, lw=2)
a.text(320, 190, "CLEAR!", ha="center", fontsize=20, weight="bold", color=INK)
a.text(320, 240, "SCORE 001250", ha="center", fontsize=11, color=INK)
a.text(320, 290, "PRESS BTNC", ha="center", fontsize=9, color="#666666")
a.text(320, 385, "or: TRY AGAIN / GAME OVER\n/ ALL CLEAR (after level 7)",
       ha="center", va="top", fontsize=9, color=NOTE)

# flow arrows between small screens
for i in range(3):
    x0 = 0.025 + i * 0.245 + W
    fig.add_artist(matplotlib.patches.FancyArrowPatch(
        (x0 + 0.003, Y + H / 2), (x0 + 0.027, Y + H / 2), transform=fig.transFigure,
        arrowstyle="-|>", mutation_scale=22, color=NOTE, lw=2))
fig.text(0.5, 0.025, "MENU  ->  RULES (level 1 only)  ->  PLAY  <->  PAUSE  ->  END  ->  next level / try again / MENU",
         ha="center", fontsize=12, color=NOTE)

fig.savefig("/home/claude/proposal/screen_sketch.png", facecolor=fig.get_facecolor())
print("ok")
