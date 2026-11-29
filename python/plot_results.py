import matplotlib                             # the charting library
matplotlib.use("Agg")                         # draw to a file, not to a window (WSL has no screen by default)
import matplotlib.pyplot as plt               # the drawing functions, nickname "plt"

# ---------- 1. YOUR MEASURED NUMBERS (copied from the simulation output) ----------
sizes   = [2, 4, 8]                           # array side N
pes     = [4, 16, 64]                         # number of PEs = N * N
total   = [1277800, 322200, 85280]            # total clocks for 100 images
per_img = [12778, 3222, 852]                  # clocks per image
util    = [99.4, 98.6, 93.1]                  # utilization in percent

# ---------- 2. SIMPLE ARITHMETIC ----------
speedup = [total[0] / t for t in total]       # how many times faster than the 2x2 (first entry / each entry)
per_pe  = [s / (p / pes[0]) * 100 for s, p in zip(speedup, pes)]   # speedup divided by how many times more PEs, in percent

# ---------- 3. PRINT THE TABLE FOR THE README ----------
print("| Array | PEs | Clocks per image | Speedup vs 2x2 | Speedup per PE | Utilization |")
print("|---|---|---|---|---|---|")
for n, p, c, s, e, u in zip(sizes, pes, per_img, speedup, per_pe, util):
    print(f"| {n}x{n} | {p} | {c:,} | {s:.2f}x | {e:.0f}% | {u}% |")

# ---------- 4. DRAW THE TWO CHARTS ----------
labels = [f"{n}x{n}\n({p} PEs)" for n, p in zip(sizes, pes)]   # x-axis labels, two lines each
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(10, 4))          # one figure with two charts side by side

bars1 = ax1.bar(labels, per_img, color="#4C78A8")              # chart 1: clocks per image
ax1.set_title("Clocks per image (lower is faster)")            # chart title
ax1.set_ylabel("Clocks per image")                             # y-axis label
ax1.bar_label(bars1, labels=[f"{c:,}" for c in per_img])       # write the value on top of each bar

bars2 = ax2.bar(labels, util, color="#F58518")                 # chart 2: utilization
ax2.set_title("PE utilization")                                # chart title
ax2.set_ylabel("Useful MACs / available MACs (%)")             # y-axis label
ax2.set_ylim(80, 100)                                          # zoom in, so differences are visible
ax2.bar_label(bars2, labels=[f"{u}%" for u in util])           # write the value on top of each bar

fig.suptitle("INT8 systolic array on MNIST (100 images), bit-exact vs Python")   # overall title
fig.tight_layout()                                             # stop labels overlapping
fig.savefig("docs/results.png", dpi=150)                       # save the picture to docs/results.png
print("saved docs/results.png")
