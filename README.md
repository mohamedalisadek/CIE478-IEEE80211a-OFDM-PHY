# IEEE 802.11a OFDM Physical Layer Simulator (MATLAB)

[![MATLAB](https://img.shields.io/badge/MATLAB-R2026a-0076A8?logo=mathworks&logoColor=white)](https://www.mathworks.com/products/matlab.html)
[![Standard](https://img.shields.io/badge/Standard-IEEE%20802.11a-1B4F72)](https://standards.ieee.org/ieee/802.11a/1232/)
[![Course](https://img.shields.io/badge/Course-CIE%20478%20%7C%20Zewail%20City-148F77)]()

A modular, unified MATLAB implementation and comparative evaluation of the **IEEE 802.11a WLAN Physical Layer (OFDM)** developed for **CIE 478: Advanced Wireless Communications** (Labs 8, 9, and 10) at the **University of Science and Technology, Zewail City**.

- **Author:** Mohammed Ali (`202200594`)
- **Instructor:** Dr. Mahmoud Abdelaziz
- **Teaching Assistants:** Eng. Ahmed Tarek, Eng. Aya Shehata
- **Full Technical Report:** [report/CIE478_IEEE80211a_Report_v2.pdf](report/CIE478_IEEE80211a_Report_v2.pdf)

---

## Overview & Key Features

All three labs share one common baseband core (`phy/`) so that every BER, constellation, PAPR, and precision comparison runs on identical math, wireless channel taps, and deterministic AWGN seeds:

- **All 8 IEEE 802.11a Data Rates (`6` to `54 Mbps`):** `BPSK` (`1/2, 3/4`), `QPSK` (`1/2, 3/4`), `16-QAM` (`1/2, 3/4`), and `64-QAM` (`2/3, 3/4`) with Gray mapping, $K_{\text{mod}}$ power normalization, and punctured $K=7$ convolutional coding (`[133, 171]_8`).
- **Complete PPDU Framing (`STS + LTS + SIGNAL + DATA`):** ASCII file ingestion, LSB-first byte-to-bit conversion, 1,000-byte segmentation, 160-sample Short Training Sequence (STS), 160-sample Long Training Sequence (LTS), and 24-bit BPSK `r=1/2` `SIGNAL` header with even parity.
- **Standard Scrambler & Two-Stage Block Interleaver:** Length-127 LFSR (`x^7 + x^4 + 1`) with IEEE 802.11a §17.3.5.2 tail-only zeroing (keeping `N_pad` whitened to avoid corner PAPR spikes) and exact scatter/gather two-stage interleaving.
- **Realistic Preamble-Driven Receiver:** Unitary 64-point IFFT/FFT (`RMS = 0.901` across all fields), STS lag-16 coarse detection + 2-symbol LTS fine timing sync, 2-symbol averaged LS channel estimation $\hat{H}[k]$, and blind LTS noise-variance estimation $\hat{\sigma}_w^2$.
- **Zero-Forcing vs. Unbiased Wiener (LMMSE) Equalization:** Direct comparison of ZF against unbiased Wiener equalization ($\div \mu_k$) with $|\hat{H}[k]|^2$-weighted Max-Log soft LLRs.
- **Controlled $2 \times 2$ Benchmark & Hardware Word-Length Sweep:**
  1. **Random Binary vs. Frame-Structured ASCII Text** (`test_file_1.txt`, 152,138 bytes / 153 frames) on the exact same PPDU pipeline (plus an unframed ideal-$H$ baseline).
  2. **Floating-Point (`double`) vs. Fixed-Point (`sfix16_En14` / `sfix16_En12` + 6-bit soft Viterbi)** plus a hardware bit-width sweep (`sfix16`, `sfix12`, `sfix10`, `sfix8`).

---

## Transceiver Architecture

```text
ASCII / Random Bytes (1,000 B/frame)
  -> [LSB-First Bits + 24-b SIGNAL + Tail/Pad]
  -> [LFSR Scrambler (x^7+x^4+1) + 6-Tail Zero]
  -> [K=7 Conv. Encoder + Puncturing (1/2, 2/3, 3/4)]
  -> [2-Stage Block Interleaver]
  -> [Gray QAM Mapper (K_mod, sfix16_En14)]
  -> [64-Subcarrier + 4-Pilot Grid -> Unitary IFFT + 16-CP + STS/LTS (sfix16_En12)]
  -> [4-Tap Frequency-Selective Indoor Channel h + Matched-Seed AWGN (double RF)]
  -> [RX ADC (sfix16_En12) -> STS/LTS Sync -> CP Strip & Unitary FFT]
  -> [2-Sym LS H_hat & Blind Noise Est. -> SIGNAL Decode]
  -> [ZF or Unbiased Wiener EQ -> Max-Log Soft LLR (x |H_hat|^2) -> Deinterleave]
  -> [Viterbi Decoder (unquant / 6-bit soft) -> Descrambler -> Recovered Bytes]
```

---

## Repository Structure

```text
CIE478-IEEE80211a-OFDM-PHY/
├── lab8_run.m                 # Lab 8: Unit checks, 8-mode BER, 4-tap channel, ZF vs. Wiener (4b, 4c)
├── lab9_run.m                 # Lab 9: Text-to-frame, Deliv. 4a (float), bit-bias/PAPR, Rand vs. Text BER
├── lab10_run.m                # Lab 10: Deliv. 4a (fixed), 2x2 matrix (4d), 8 rates (4e, 4f), WL sweep
├── test_file_1.txt            # 152,138-byte ASCII verification file (153 x <=1,000 B frames)
├── phy/                       # Shared IEEE 802.11a PHY core (Float & Fixed switches)
│   ├── phy_config.m           # 8 modes, 64-bin grid, STS/LTS templates, 4-tap h, sfix budget
│   ├── text_to_frames.m       # File/byte ingestion, 1,000-B segmentation & bit statistics
│   ├── build_ppdu_frame.m     # LSB-first bits, 24-bit SIGNAL header, symbol/pad sizing
│   ├── scrambler_80211a.m     # Length-127 LFSR scrambler/descrambler (x^7 + x^4 + 1)
│   ├── interleaver_80211a.m   # 2-stage IEEE 802.11a block interleaver / deinterleaver
│   ├── fec_codec.m            # K=7 encoder/puncturer + unquant/6-bit soft/hard Viterbi
│   ├── qam_modem.m            # Gray BPSK/QPSK/16/64-QAM mapper + Max-Log soft LLR demapper
│   ├── ofdm_tx.m              # Unified Float/Fixed OFDM TX with PAPR & clip telemetry
│   ├── wireless_channel.m     # 4-tap indoor FIR channel + deterministic RandStream AWGN
│   └── ofdm_rx.m              # Unified Float/Fixed RX (STS/LTS sync, H_hat, blind sigma^2, ZF/Wiener)
├── results/                   # Saved MATLAB .mat metrics and high-res PNG plots
└── report/
    ├── CIE478_IEEE80211a_Report_v2.pdf   # Final 16-page compiled LaTeX report
    ├── CIE478_IEEE80211a_Report_v2.tex   # LaTeX source
    ├── make_figures.py                   # Reproducible vector PDF plot generator from results/*.mat
    └── figures/                          # Vector PDF figures embedded in the report
```

---

## Quick Start

### Requirements
- **MATLAB** (verified on **R2026a**) with **Communications Toolbox** and **Fixed-Point Designer**.
- *(Optional, to rebuild vector report figures)* Python 3 with `numpy`, `scipy`, and `matplotlib`.

### Run the Three Labs in MATLAB
```matlab
addpath('phy');
lab8_run    % Unit tests (Annex G Table G.8), all 8 modes, channel response, ZF vs. Wiener
lab9_run    % Text-to-frame demo, 8/8 noiseless float recovery, PAPR CCDF, Random vs. Text BER
lab10_run   % 8/8 noiseless fixed recovery, 2x2 Float vs. Fixed matrix, all 8 rates, sfix8..16 sweep
```

### Regenerate Vector Report Figures (Optional)
```bash
python report/make_figures.py
```

---

## Verified Key Results

| Experiment / Check | Key Quantitative Result | Engineering Takeaway |
| :--- | :--- | :--- |
| **Unit Checks (`lab8_run`)** | Annex G Table G.8 FEC (`48/48`), all 4 Gray modems ($E=1$), Scrambler, Interleaver: **PASS** | Bit-exact compliance with IEEE 802.11a |
| **Noiseless Full-File Recovery (`4a`)** | **16/16 PASS** (8 rates $\times$ Float & `sfix16`): `0` bit/byte errors on 152,138 B (153 frames), `0` sync err | End-to-end framing, sync, `SIGNAL`, and fixed-point datapath verified |
| **Mode Schemes (`6–54 Mbps`)** | `12 Mbps (QPSK 1/2)` beats `9 Mbps (BPSK 3/4)` by $\approx 1\text{ dB}$ (`2.65e-4` vs. `1.17e-3` @ 6 dB) | Rate control should skip 9 Mbps and jump from 6 to 12 Mbps |
| **ZF vs. Wiener (`54 Mbps`, `4b/4c`)** | Wiener lowers BER by **$2.65\times$ @ 20 dB** (`3.68e-3` vs. `9.75e-3`, `0` err @ 24 dB); EVM `13.77%` vs. `13.96%` | Always prefer unbiased Wiener + $|\hat{H}_k|^2$ LLRs on frequency-selective channels |
| **Random vs. Framed Text (`lab9_run`)** | ASCII has `bit 7 = 0`, `bit 5 = 0.923`; scrambler cuts peak PAPR `11.05 -> 10.25 dB` and matches random BER; LTS est. costs `1.2–1.5 dB` vs. ideal $H$ | Keep scrambler ON for consistent BER/PAPR; budget `~1.5 dB` for real LTS estimation |
| **Float vs. Fixed (`4d–4f` & WL Sweep)** | `sfix16` (`79.3 dB` SQNR) & `sfix12` (`55.0 dB`) stay within **`< 0.2 dB`** of 64-b float; `sfix10` (`43.0 dB`) loses `~0.7 dB`; `sfix8` (`30.9 dB`) collapses (`0.29` BER floor) | **`sfix12`–`sfix16` + 6-bit soft Viterbi** is the hardware sweet spot vs. floating-point |

---

## Selected Simulation Plots

| All 8 IEEE 802.11a Modes (Float) | ZF vs. Wiener Equalization (54 Mbps) |
| :---: | :---: |
| ![All 8 Modes BER](results/lab8_fig2_all_modes_float.png) | ![ZF vs Wiener BER](results/lab8_fig3_zf_vs_wiener_64qam.png) |

| Random vs. Framed ASCII Text (Float) | $2\times 2$ Matrix: Float vs. Fixed (`sfix16`) |
| :---: | :---: |
| ![Random vs Framed BER](results/lab9_fig2_rand_vs_framed_float.png) | ![Float vs Fixed 2x2 Matrix](results/lab10_fig1_2x2_float_vs_fixed.png) |

| Hardware Word-Length Sweep (`sfix8`–`sfix16` vs. Float) |
| :---: |
| ![Hardware Word-Length Sweep](results/lab10_fig3_hardware_wordlength_sweep.png) |

---

## References

1. IEEE Std 802.11a-1999, *High-Speed Physical Layer in the 5 GHz Band*, IEEE, 1999.
2. A. Goldsmith, *Wireless Communications*, Ch. 12: "Multicarrier Modulation," Cambridge University Press, 2005.
3. M. Abdelaziz, A. Tarek, and A. Shehata, *CIE 478: Implementation of IEEE 802.11a WLAN Physical Layer (OFDM) — Labs 8, 9 & 10*, Zewail City.
4. MathWorks, *Fixed-Point Designer Documentation (R2026a): Benefits of Fixed-Point Hardware*, 2026.
5. IEEE Std 754-2019, *IEEE Standard for Floating-Point Arithmetic*, IEEE, Jul. 2019.
