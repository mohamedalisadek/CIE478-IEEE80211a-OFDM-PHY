"""Generate publication-grade vector PDF figures from verified MATLAB .mat datasets.
Visual style: clean Times serif typography, refined colorblind-friendly jewel palette,
minimalist open spines, subtle grids, and zero visual clutter.
"""
import os
import numpy as np
import scipy.io as sio
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES_DIR = os.path.join(ROOT, "results")
FIG_DIR = os.path.join(ROOT, "report", "figures")
os.makedirs(FIG_DIR, exist_ok=True)

plt.rcParams.update({
    "font.family": "serif",
    "font.serif": ["Times New Roman", "STIXGeneral", "DejaVu Serif"],
    "mathtext.fontset": "stix",
    "font.size": 8.8,
    "axes.titlesize": 9.3,
    "axes.labelsize": 8.8,
    "xtick.labelsize": 8.0,
    "ytick.labelsize": 8.0,
    "legend.fontsize": 7.6,
    "axes.linewidth": 0.75,
    "axes.edgecolor": "#333333",
    "lines.linewidth": 1.35,
    "lines.markersize": 4.4,
    "grid.color": "#e2e6ea",
    "grid.linewidth": 0.55,
    "savefig.bbox": "tight",
    "savefig.pad_inches": 0.04,
})

def style_ax(ax, grid_axis="both"):
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.grid(True, which="major", axis=grid_axis, linestyle="-", alpha=0.9)
    ax.tick_params(direction="out", length=3.0, width=0.65, colors="#222222")

def nz(arr):
    a = np.asarray(arr, dtype=float).copy()
    a[a <= 0] = np.nan
    return a

d8 = sio.loadmat(os.path.join(RES_DIR, "lab8_metrics.mat"), squeeze_me=True, struct_as_record=False)
d9 = sio.loadmat(os.path.join(RES_DIR, "lab9_metrics.mat"), squeeze_me=True, struct_as_record=False)
d10 = sio.loadmat(os.path.join(RES_DIR, "lab10_metrics.mat"), squeeze_me=True, struct_as_record=False)
dc = sio.loadmat(os.path.join(RES_DIR, "constellation_20dB.mat"), squeeze_me=True, struct_as_record=False)

# Refined, colorblind-aware academic jewel palette for 8 rates
C8 = [
    "#1B4F72",  # 6 Mbps  - Deep Sapphire
    "#C0392B",  # 9 Mbps  - Warm Crimson
    "#148F77",  # 12 Mbps - Emerald Teal
    "#7D3C98",  # 18 Mbps - Royal Violet
    "#D35400",  # 24 Mbps - Burnt Amber
    "#2980B9",  # 36 Mbps - Cerulean Blue
    "#6C8E23",  # 48 Mbps - Olive Sage
    "#A93260",  # 54 Mbps - Deep Plum
]
M8 = ["o", "s", "^", "D", "v", "P", "X", "*"]
LS8 = ["-", "--", "-", "--", "-", "--", "-.", "-"]
RATE_LBLS = [
    "6 Mbps (BPSK 1/2)", "9 Mbps (BPSK 3/4)",
    "12 Mbps (QPSK 1/2)", "18 Mbps (QPSK 3/4)",
    "24 Mbps (16-QAM 1/2)", "36 Mbps (16-QAM 3/4)",
    "48 Mbps (64-QAM 2/3)", "54 Mbps (64-QAM 3/4)",
]

# ------------------------------------------------------------------
# 1. All 8 Modes BER Waterfall (Chapter 1)
# ------------------------------------------------------------------
fig, ax = plt.subplots(figsize=(5.6, 3.15))
snr = d8["snrModes"]
for i in range(8):
    ax.semilogy(snr, nz(d8["berModes"][i]), color=C8[i], linestyle=LS8[i],
                marker=M8[i], markerfacecolor="white", markeredgewidth=1.0,
                label=RATE_LBLS[i])
style_ax(ax)
ax.set_xlim(0, 26)
ax.set_ylim(1e-5, 1.0)
ax.set_xticks(range(0, 27, 2))
ax.set_xlabel("Received SNR (dB)")
ax.set_ylabel("Bit error rate (BER)")
ax.legend(loc="lower left", ncol=2, frameon=True, facecolor="white", edgecolor="#d0d7de", framealpha=0.96)
fig.savefig(os.path.join(FIG_DIR, "fig_all_modes_float.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 2. 4-Tap Wireless Channel Frequency Response (Chapter 3)
# ------------------------------------------------------------------
f_MHz = d8["f_MHz"]
H_magDb = d8["H_magDb"]
H_phase = dc["H_phase"]
k_idx = np.arange(-32, 32)
act = (np.abs(k_idx) >= 1) & (np.abs(k_idx) <= 26)

fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(5.5, 3.1), sharex=True, gridspec_kw={"hspace": 0.16})
ax1.plot(f_MHz, H_magDb, color="#1F618D", linewidth=1.35, label="All 64 subcarriers")
ax1.fill_between(f_MHz, H_magDb, 0, color="#2980B9", alpha=0.07)
ax1.plot(f_MHz[act], H_magDb[act], "o", color="#D94A38", markeredgecolor="white",
         markeredgewidth=0.35, markersize=3.5, label="52 active tones (48 data + 4 pilots)")
ax1.axhline(0, color="#88929b", linestyle=":", linewidth=0.75)
style_ax(ax1)
ax1.set_ylabel(r"$|H(f)|$ (dB)")
ax1.set_ylim(-6.5, 5.8)
ax1.legend(loc="lower left", frameon=True, facecolor="white", edgecolor="#d0d7de")

ax2.plot(f_MHz, H_phase, color="#148F77", linewidth=1.35)
ax2.fill_between(f_MHz, H_phase, 0, color="#148F77", alpha=0.07)
ax2.axhline(0, color="#88929b", linestyle=":", linewidth=0.75)
style_ax(ax2)
ax2.set_xlim(-10, 10)
ax2.set_xlabel("Baseband frequency (MHz)")
ax2.set_ylabel("Phase (deg)")
fig.savefig(os.path.join(FIG_DIR, "fig_ch_response.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 3. ZF vs. Wiener BER (54 Mbps, 64-QAM r=3/4) — Deliverable 4b (Chapter 3)
# ------------------------------------------------------------------
fig, ax = plt.subplots(figsize=(5.3, 2.9))
ax.semilogy(d8["snrEq"], nz(d8["berZF"]), "--s", color="#C0392B", markerfacecolor="white",
            markeredgewidth=1.05, label="Zero-Forcing (ZF)")
ax.semilogy(d8["snrEq"], nz(d8["berWiener"]), "-o", color="#1B4F72", markerfacecolor="#1B4F72",
            label="Wiener (LMMSE) + CSI-weighted LLR")
style_ax(ax)
ax.set_xlim(10, 26)
ax.set_ylim(5e-6, 1.0)
ax.set_xticks(range(10, 27, 2))
ax.set_xlabel("Received SNR (dB)")
ax.set_ylabel("Bit error rate (BER)")
ax.legend(loc="lower left", frameon=True, facecolor="white", edgecolor="#d0d7de")
fig.savefig(os.path.join(FIG_DIR, "fig_zf_vs_wiener.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 4. 64-QAM ZF vs. Wiener Constellations @ 20 dB — Deliverable 4c (Chapter 3)
# ------------------------------------------------------------------
pam64 = np.array([-7, -5, -3, -1, 1, 3, 5, 7]) / np.sqrt(42.0)
Ig, Qg = np.meshgrid(pam64, pam64)
ideal64 = Ig.ravel() + 1j * Qg.ravel()

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(5.8, 2.75), sharey=True, gridspec_kw={"wspace": 0.14})
for ax, syms, title, col in [
    (ax1, dc["constZF"], f"Zero-Forcing (EVM = {float(dc['evmZF']):.1f}%)", "#D94A38"),
    (ax2, dc["constW"],  f"Wiener / LMMSE (EVM = {float(dc['evmW']):.1f}%)", "#2471A3"),
]:
    ax.scatter(np.real(syms), np.imag(syms), s=3.0, color=col, alpha=0.32, edgecolors="none", rasterized=True)
    ax.plot(np.real(ideal64), np.imag(ideal64), "o", color="#1A252F", markersize=2.7,
            markerfacecolor="none", markeredgewidth=0.7, label="Ideal 64-QAM")
    style_ax(ax)
    ax.set_aspect("equal", adjustable="box")
    ax.set_xlim(-1.45, 1.45)
    ax.set_ylim(-1.45, 1.45)
    ax.set_xticks([-1, -0.5, 0, 0.5, 1])
    ax.set_yticks([-1, -0.5, 0, 0.5, 1])
    ax.set_xlabel("In-phase ($I$)")
    ax.set_title(title, fontsize=8.8)
ax1.set_ylabel("Quadrature ($Q$)")
fig.savefig(os.path.join(FIG_DIR, "fig_const_zf_wiener.pdf"), dpi=300)
plt.close(fig)

# ------------------------------------------------------------------
# 5. Payload Bit Statistics & PAPR CCDF (Chapter 4)
# ------------------------------------------------------------------
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(5.8, 2.55), gridspec_kw={"wspace": 0.28})
x = np.arange(8)
w = 0.36
ax1.bar(x - w/2, d9["randInfo"].probOneByBit, width=w, color="#2E86C1", edgecolor="#1B4F72",
        linewidth=0.6, alpha=0.88, label="Random binary")
ax1.bar(x + w/2, d9["textInfo"].probOneByBit, width=w, color="#E06D43", edgecolor="#A04000",
        linewidth=0.6, alpha=0.90, label="ASCII text")
ax1.axhline(0.5, color="#7f8c8d", linestyle=":", linewidth=0.8)
style_ax(ax1, grid_axis="y")
ax1.set_xticks(x)
ax1.set_ylim(0, 1.05)
ax1.set_xlabel("Bit position in byte (0 = LSB, 7 = MSB)")
ax1.set_ylabel(r"Probability $P(\mathrm{bit}=1)$")
ax1.set_title("Payload bit-1 probability", fontsize=8.8)
ax1.legend(loc="upper left", frameon=True, facecolor="white", edgecolor="#d0d7de")

pg = d9["paprGrid"]
ax2.semilogy(pg, np.maximum(d9["ccdfRand"], 1e-4), "-", color="#1B4F72", linewidth=1.45, label="Framed random")
ax2.semilogy(pg, np.maximum(d9["ccdfTOff"], 1e-4), "--", color="#C0392B", linewidth=1.45, label="Framed text (scrambler off)")
ax2.semilogy(pg, np.maximum(d9["ccdfTOn"], 1e-4), ":", color="#148F77", linewidth=1.8, label="Framed text (scrambler on)")
style_ax(ax2)
ax2.set_xlim(3, 12)
ax2.set_ylim(1e-3, 1.0)
ax2.set_xlabel(r"PAPR threshold $\gamma_0$ (dB)")
ax2.set_ylabel(r"$\mathrm{Pr}(\mathrm{PAPR} > \gamma_0)$")
ax2.set_title("OFDM symbol PAPR CCDF (36 Mbps)", fontsize=8.8)
ax2.legend(loc="lower left", frameon=True, facecolor="white", edgecolor="#d0d7de", fontsize=7.0)
fig.savefig(os.path.join(FIG_DIR, "fig_bitstats_papr.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 6. Float BER: Random Binary vs. Frame-Structured Text (Chapter 4)
# ------------------------------------------------------------------
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(5.8, 2.75), sharey=True, gridspec_kw={"wspace": 0.14})
for ax, tag, title, xl in [
    (ax1, "r36", "16-QAM, $r=3/4$ (36 Mbps)", (6, 20)),
    (ax2, "r54", "64-QAM, $r=3/4$ (54 Mbps)", (12, 26)),
]:
    s = getattr(d9["berFloatComp"], tag)
    ax.semilogy(s.snr, nz(s.randPPDU), "-o", color="#1B4F72", markerfacecolor="white", markeredgewidth=1.0, label="Framed random (scr. on)")
    ax.semilogy(s.snr, nz(s.textScrOn), "--s", color="#148F77", markerfacecolor="white", markeredgewidth=1.0, label="Framed text (scr. on)")
    ax.semilogy(s.snr, nz(s.textScrOff), "-.^", color="#C0392B", markerfacecolor="white", markeredgewidth=1.0, label="Framed text (scr. off)")
    ax.semilogy(s.snr, nz(s.unframedOracle), ":d", color="#7D3C98", markerfacecolor="#7D3C98", label="Unframed random (ideal $H$)")
    style_ax(ax)
    ax.set_xlim(*xl)
    ax.set_ylim(5e-6, 1.0)
    ax.set_xlabel("Received SNR (dB)")
    ax.set_title(title, fontsize=8.8)
ax1.set_ylabel("Bit error rate (BER)")
ax1.legend(loc="lower left", frameon=True, facecolor="white", edgecolor="#d0d7de", fontsize=6.9)
fig.savefig(os.path.join(FIG_DIR, "fig_rand_vs_framed_float.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 7. 2x2 Matrix: Float vs. Fixed (sfix16) on Random & Framed Text — Deliv. 4d (Chapter 5)
# ------------------------------------------------------------------
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(5.8, 2.8), sharey=True, gridspec_kw={"wspace": 0.14})
for ax, tag, title, xl in [
    (ax1, "r36", "16-QAM, $r=3/4$ (36 Mbps, Deliv. 4d)", (6, 20)),
    (ax2, "r54", "64-QAM, $r=3/4$ (54 Mbps)", (12, 26)),
]:
    s = getattr(d10["matrix2x2"], tag)
    ax.semilogy(s.snr, nz(s.randFloat), "-o", color="#1B4F72", markerfacecolor="white", markeredgewidth=1.0, label="Random — float")
    ax.semilogy(s.snr, nz(s.randFixed), "--s", color="#2E86C1", markerfacecolor="white", markeredgewidth=1.0, label="Random — fixed (sfix16)")
    ax.semilogy(s.snr, nz(s.textFloat), "-^", color="#C0392B", markerfacecolor="white", markeredgewidth=1.0, label="Framed text — float")
    ax.semilogy(s.snr, nz(s.textFixed), "--d", color="#D68910", markerfacecolor="white", markeredgewidth=1.0, label="Framed text — fixed (sfix16)")
    ax.semilogy(s.snr, nz(s.textFixedScrOff), ":v", color="#148F77", markerfacecolor="white", markeredgewidth=1.0, label="Framed text — fixed (scr. off)")
    style_ax(ax)
    ax.set_xlim(*xl)
    ax.set_ylim(5e-6, 1.0)
    ax.set_xlabel("Received SNR (dB)")
    ax.set_title(title, fontsize=8.6)
ax1.set_ylabel("Bit error rate (BER)")
ax1.legend(loc="lower left", frameon=True, facecolor="white", edgecolor="#d0d7de", fontsize=6.7)
fig.savefig(os.path.join(FIG_DIR, "fig_2x2_float_vs_fixed.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 8. All 8 Rates: Float vs. Fixed (sfix16) — Deliverables 4e & 4f (Chapter 5)
# ------------------------------------------------------------------
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(5.9, 2.95), sharey=True, gridspec_kw={"wspace": 0.12})
snrAll = d10["snrAll"]
for ax, data, title in [
    (ax1, d10["berAllFloat"], "Floating-point (Deliv. 4e)"),
    (ax2, d10["berAllFixed"], "Fixed-point sfix16 (Deliv. 4f)"),
]:
    for i in range(8):
        ax.semilogy(snrAll, nz(data[i]), color=C8[i], linestyle=LS8[i],
                    marker=M8[i], markerfacecolor="white", markeredgewidth=0.85,
                    markersize=3.7, label=RATE_LBLS[i])
    style_ax(ax)
    ax.set_xlim(0, 26)
    ax.set_ylim(1e-5, 1.0)
    ax.set_xticks(range(0, 27, 4))
    ax.set_xlabel("Received SNR (dB)")
    ax.set_title(title, fontsize=8.8)
ax1.set_ylabel("Bit error rate (BER)")
handles, labels = ax1.get_legend_handles_labels()
fig.legend(handles, labels, loc="lower center", bbox_to_anchor=(0.5, -0.19),
           ncol=4, frameon=True, facecolor="white", edgecolor="#d0d7de", fontsize=7.0)
fig.savefig(os.path.join(FIG_DIR, "fig_all_rates_float_fixed.pdf"))
plt.close(fig)

# ------------------------------------------------------------------
# 9. Hardware Precision Sweep (sfix8 / 10 / 12 / 16 vs Float) (Chapter 5)
# ------------------------------------------------------------------
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(5.8, 2.65), gridspec_kw={"wspace": 0.28})
snrWL = d10["snrWL"]
bw = d10["berWL"]
wlList = d10["wlList"]
sqnrWL = d10["sqnrWL"]

ax1.semilogy(snrWL, nz(bw[0]), "-o", color="#1A252F", markerfacecolor="#1A252F", label="Float (64-b IEEE-754)")
wl_styles = [("--s", "#2471A3"), ("-.^", "#148F77"), ("-d", "#D68910"), (":v", "#C0392B")]
for wi, (st, col) in enumerate(wl_styles):
    ax1.semilogy(snrWL, nz(bw[wi + 1]), st, color=col, markerfacecolor="white", markeredgewidth=1.0,
                 label=f"sfix{int(wlList[wi])} ({sqnrWL[wi]:.1f} dB)")
style_ax(ax1)
ax1.set_xlim(10, 26)
ax1.set_ylim(5e-6, 1.0)
ax1.set_xlabel("Received SNR (dB)")
ax1.set_ylabel("Bit error rate (BER)")
ax1.set_title("Word-length BER sweep (54 Mbps)", fontsize=8.8)
ax1.legend(loc="lower left", frameon=True, facecolor="white", edgecolor="#d0d7de", fontsize=6.9)

# Color-match each bar on the right directly to its BER curve on the left
cats = ["sfix8", "sfix10", "sfix12", "sfix16"]
sq_asc = sqnrWL[::-1]
bar_cols = ["#C0392B", "#D68910", "#148F77", "#2471A3"]
bar_edges = ["#7B241C", "#9A7D0A", "#0E6251", "#1B4F72"]
bars = ax2.bar(cats, sq_asc, width=0.55, color=bar_cols, edgecolor=bar_edges, linewidth=0.75, alpha=0.90)
style_ax(ax2, grid_axis="y")
ax2.set_ylim(0, 94)
ax2.set_ylabel("TX quantization SQNR (dB)")
ax2.set_title("Word length vs. datapath SQNR", fontsize=8.8)
for b, val in zip(bars, sq_asc):
    ax2.text(b.get_x() + b.get_width()/2, val + 2.5, f"{val:.1f} dB",
             ha="center", va="bottom", fontsize=7.6, fontweight="bold", color="#222222")
fig.savefig(os.path.join(FIG_DIR, "fig_wordlength_sweep.pdf"))
plt.close(fig)

print("Generated 9 colorful elegant vector PDF figures in:", FIG_DIR)
