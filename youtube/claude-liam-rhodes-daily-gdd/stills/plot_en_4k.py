import csv, sys, datetime as dt, collections
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
from matplotlib import font_manager

out = sys.argv[1]
font_manager.fontManager.addfont(r"C:\Windows\Fonts\msyh.ttc")
plt.rcParams["font.family"] = font_manager.FontProperties(fname=r"C:\Windows\Fonts\msyh.ttc").get_name()

SURF, INK, INK2, GRID, BLUE = "#191919", "#ececec", "#9a9a9a", "#2c2c2c", "#338ced"

rows = list(csv.DictReader(open("commits.csv", encoding="utf-8")))
for r in rows:
    r["t"] = dt.datetime.fromisoformat(r["date"]).replace(tzinfo=None)
    r["gd"] = int(r["GDScript"])

start = dt.datetime(2026, 9, 16, 9, 23)   # oldest .gd file on disk
first = rows[0]
end = dt.datetime(2026, 12, 8)

marks = [("A2", dt.datetime(2026, 10, 7)), ("A3", dt.datetime(2026, 10, 15)),
         ("A5", dt.datetime(2026, 10, 30)), ("A6", dt.datetime(2026, 11, 8)),
         ("A7·A8", dt.datetime(2026, 11, 22, 12))]

def style(ax):
    ax.set_facecolor(SURF)
    for s in ("top", "right", "left"):
        ax.spines[s].set_visible(False)
    ax.spines["bottom"].set_color("#555555")
    ax.tick_params(colors=INK2, labelsize=13, length=0, pad=8)
    ax.grid(axis="y", color=GRID, linewidth=1)
    ax.set_axisbelow(True)
    ax.set_xlim(dt.datetime(2026, 9, 12), end)
    ax.xaxis.set_major_locator(mdates.DayLocator(bymonthday=[1, 15]))
    ax.xaxis.set_major_formatter(mdates.DateFormatter("%b %d"))

def growth(ax, big):
    style(ax)
    xs = [r["t"] for r in rows] + [end]
    ys = [r["gd"] for r in rows] + [rows[-1]["gd"]]
    ax.fill_between(xs, ys, step="post", color=BLUE, alpha=0.18, linewidth=0)
    ax.step(xs, ys, where="post", color=BLUE, linewidth=2.5)
    # before git: dashed ramp from the first file to the first commit
    ax.plot([start, first["t"]], [0, first["gd"]], color=BLUE, linewidth=2, linestyle=(0, (4, 3)))
    ax.scatter([start], [0], s=70, color=BLUE, edgecolor=SURF, linewidth=2, zorder=5)
    ax.annotate("Sep 16: first .gd file\n(git from Oct 3)", (start, 0), xytext=(10, 80),
                textcoords="offset points", color=INK2, fontsize=13)
    top = rows[-1]["gd"]
    ax.set_ylim(0, top * 1.18)
    for name, t in marks:
        ax.axvline(t, color="#444444", linewidth=1, linestyle=(0, (2, 3)), zorder=0)
        ax.text(t, top * 1.13, name, color=INK2, fontsize=13, ha="center")
    ax.yaxis.set_major_formatter(matplotlib.ticker.FuncFormatter(lambda v, _: f"{v/1000:g}k" if v else "0"))
    ax.annotate(f"{top:,} lines", (rows[-1]["t"], top), xytext=(-10, 12), textcoords="offset points",
                color=INK, fontsize=20 if big else 16, ha="right", fontweight="bold")
    ax.set_title("GDScript lines of code (cumulative)", color=INK, fontsize=18, loc="left", pad=14)

def commits(ax):
    style(ax)
    per = collections.Counter(r["t"].date() for r in rows)
    days = sorted(per)
    ax.bar([dt.datetime.combine(d, dt.time(12)) for d in days], [per[d] for d in days],
           width=0.8, color=BLUE, edgecolor=SURF, linewidth=1)
    ax.set_ylim(0, max(per.values()) + 1)
    ax.yaxis.set_major_locator(matplotlib.ticker.MaxNLocator(integer=True, nbins=4))
    for name, t in marks:
        ax.axvline(t, color="#444444", linewidth=1, linestyle=(0, (2, 3)), zorder=0)
    ax.set_title(f"Git commits per day ({len(rows)} commits on {len(days)} days)", color=INK, fontsize=18, loc="left", pad=14)

# 1) combined 1920x1080 frame for the video
fig = plt.figure(figsize=(19.2, 10.8), dpi=200, facecolor=SURF)
gs = fig.add_gridspec(2, 1, height_ratios=[3, 1.1], hspace=0.38, left=0.06, right=0.97, top=0.80, bottom=0.07)
fig.text(0.06, 0.92, "Rhodes Daily · From Zero in 12 Weeks", color=INK, fontsize=34, fontweight="bold")
gd_files = int(sys.argv[2]); py = rows[-1]["Python"]; sh = rows[-1]["Shader"]
fig.text(0.06, 0.865, f"Sep 16 → Dec 4, 2026   ·   {len(rows)} commits   ·   {gd_files} GDScript files   ·   "
         f"plus {int(py):,} lines of Python tools and {int(sh):,} lines of shaders", color=INK2, fontsize=17)
growth(fig.add_subplot(gs[0]), True)
commits(fig.add_subplot(gs[1]))
fig.savefig(f"{out}/evidence_4k_en.png", facecolor=SURF)

# 2) each chart alone
for name, fn, h in (("code_growth_en", lambda a: growth(a, False), 7), ("commits_per_day_en", commits, 4)):
    f = plt.figure(figsize=(14, h), dpi=150, facecolor=SURF)
    a = f.add_axes([0.07, 0.12, 0.9, 0.72])
    fn(a)
    pass  # f.savefig(f"{out}/{name}.png", facecolor=SURF)
print("ok")
