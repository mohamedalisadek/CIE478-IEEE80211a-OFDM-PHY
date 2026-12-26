%LAB8_RUN Lab 8: IEEE 802.11a Mode-Scheme Comparison & Core OFDM Transceiver (Float).
%   1. Runs unit self-checks (Annex G Table G.8 FEC, scrambler & interleaver).
%   2. Prints analytical mode-scheme comparison table (6..54 Mbps).
%   3. Plots 4-tap indoor channel frequency response (Fig 8.1).
%   4. Compares all 8 IEEE 802.11a modes BER vs. SNR in floating-point (Fig 8.2 / Deliv. 4e).
%   5. Compares ZF vs. Wiener EQ BER & constellations at 64-QAM r=3/4 (Figs 8.3 & 8.4 / Deliv. 4b, 4c).

clear; clc; close all;
rootDir = fileparts(mfilename('fullpath'));
addpath(fullfile(rootDir, 'phy'));
resDir  = fullfile(rootDir, 'results');
if ~exist(resDir, 'dir'), mkdir(resDir); end
if usejava('desktop'), figVis = 'on'; else, figVis = 'off'; end

fprintf('=========================================================================\n');
fprintf(' LAB 8: IEEE 802.11a MODE SCHEMES & CORE FLOATING-POINT OFDM TRANSCEIVER\n');
fprintf('=========================================================================\n\n');

%% 1. Core PHY Unit Self-Checks (Annex G Table G.8 + Scrambler + Interleaver)
cfgCheck = phy_config(6);
% IEEE 802.11a Annex G Table G.8 SIGNAL bits (36 Mbps, 100 bytes)
sigTest   = [1 0 1 1 0 0 0 1 0 0 1 1 0 0 0 0 0 0 0 0 0 0 0 0].';
annexG_G8 = [1 1 0 1 0 0 0 1 1 0 1 0 0 0 0 1 0 0 0 0 0 0 1 0 ...
             0 0 1 1 1 1 1 0 0 1 1 1 0 0 0 0 0 0 0 0 0 0 0 0].';
codedTest = fec_codec(sigTest, cfgCheck.signalMode, cfgCheck, 'encode');
assert(isequal(codedTest, annexG_G8), 'Annex G Table G.8 FEC mismatch!');

for modName = {'BPSK', 'QPSK', '16QAM', '64QAM'}
    mKey = modName{1};
    nb   = find(strcmp(mKey, {'BPSK','QPSK','','16QAM','','64QAM'}));
    M    = 2^nb;
    bMat = mod(floor((0:M-1).' ./ (2.^(nb-1:-1:0))), 2);
    bVec = reshape(bMat.', [], 1);
    syms = qam_modem(bVec, mKey, 'map');
    assert(abs(mean(abs(syms).^2) - 1) < 1e-12, '%s avg power != 1', mKey);
    assert(isequal(qam_modem(syms, mKey, 'demap_hard'), bVec), '%s demap mismatch', mKey);
end

randVec = randi(RandStream('mt19937ar', 'Seed', 1), [0 1], 288, 1);
assert(isequal(scrambler_80211a(scrambler_80211a(randVec)), randVec), 'Scrambler not self-inverse!');
assert(isequal(interleaver_80211a(interleaver_80211a(randVec, 288, 6, 'interleave'), 288, 6, 'deinterleave'), randVec), ...
    'Interleaver not invertible!');
fprintf('[PASS] Unit checks: Annex G Table G.8 FEC (48/48), all 4 QAM Gray modems (E=1), Scrambler, Interleaver.\n\n');

%% 2. Analytical Mode-Scheme Comparison Table (Why 8 Modes Exist)
fprintf('--- IEEE 802.11a Supported Modes Comparison ---\n');
fprintf('%-6s %-6s %-6s %-6s %-6s %-6s %-8s %-8s %-6s %-8s\n', ...
    'Mbps', 'Mod', 'Rate', 'NBPSC', 'NCBPS', 'NDBPS', 'K_mod', 'd_min', 'dfree', 'SpecEff');
for r = cfgCheck.allRates
    c = phy_config(r);
    m = c.mode;
    specEff = m.N_BPSC * m.rateVal; % Info bits per data subcarrier
    fprintf('%-6d %-6s %-6s %-6d %-6d %-6d %-8.4f %-8.4f %-6d %-8.2f\n', ...
        m.rateMbps, m.modType, m.codeRate, m.N_BPSC, m.N_CBPS, m.N_DBPS, ...
        m.K_mod, m.d_min, m.d_free, specEff);
end
fprintf('\n');

%% 3. Figure 8.1: 4-Tap Wireless Channel Frequency Response
H_fft   = fft(cfgCheck.h, cfgCheck.N_FFT);
H_shift = fftshift(H_fft);
f_MHz   = (-32:31) * (cfgCheck.deltaF / 1e6);
H_magDb = 20 * log10(abs(H_shift));
H_phase = unwrap(angle(H_shift)) * (180 / pi);
actMask = (abs(-32:31) >= 1) & (abs(-32:31) <= 26);

fprintf('--- 4-Tap Indoor Wireless Channel ---\n');
fprintf('  ||h||_2^2 = %.4f | Active |H(f)| range = [%.2f, +%.2f] dB (Selectivity = %.2f dB)\n\n', ...
    sum(abs(cfgCheck.h).^2), min(H_magDb(actMask)), max(H_magDb(actMask)), ...
    max(H_magDb(actMask)) - min(H_magDb(actMask)));

f1 = figure('Visible', figVis, 'Color', 'w', 'Position', [100 100 820 460]);
subplot(2,1,1);
plot(f_MHz, H_magDb, 'b-', 'LineWidth', 1.4); hold on;
plot(f_MHz(actMask), H_magDb(actMask), 'ro', 'MarkerSize', 4.5, 'MarkerFaceColor', 'r');
grid on; ylabel('|H(f)| (dB)');
title('4-Tap Frequency-Selective Indoor Wireless Channel (64-pt FFT)');
legend('All 64 Subcarriers', '52 Active Subcarriers (48 Data + 4 Pilots)', 'Location', 'southwest');
xlim([-10 10]);

subplot(2,1,2);
plot(f_MHz, H_phase, 'Color', [0.05 0.45 0.45], 'LineWidth', 1.4);
grid on; xlabel('Baseband Frequency (MHz)'); ylabel('Phase (deg)');
xlim([-10 10]);
saveas(f1, fullfile(resDir, 'lab8_fig1_channel_response.png'));

%% 4. Figure 8.2: All 8 IEEE 802.11a Modes BER vs. SNR (Floating-Point, Wiener EQ)
snrModes  = 0:2:26;
nFrames8  = 25; % 25 x 1000 bytes = 200,000 bits per SNR point per mode
allRates  = cfgCheck.allRates;
berModes  = zeros(length(allRates), length(snrModes));

fprintf('--- Running All-8-Modes BER Sweep (Float, Wiener EQ, %d frames/SNR) ---\n', nFrames8);
rsData = RandStream('mt19937ar', 'Seed', 202200594);
randPayloads = uint8(randi(rsData, [0 255], 1000, nFrames8));

for ri = 1:length(allRates)
    rate = allRates(ri);
    cfg  = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', ...
        'useFrame', true, 'useScrambler', true, 'useInterleaver', true);
    for si = 1:length(snrModes)
        totErr = 0; totBits = 0;
        for fr = 1:nFrames8
            frame = build_ppdu_frame(randPayloads(:, fr), cfg);
            txOut = ofdm_tx(frame, cfg);
            seed  = 10000 * ri + 100 * si + fr;
            chOut = wireless_channel(txOut.txSignal, cfg, snrModes(si), seed);
            rxOut = ofdm_rx(chOut, txOut, cfg);
            totErr  = totErr  + rxOut.numBitErr;
            totBits = totBits + frame.numBits;
        end
        berModes(ri, si) = totErr / totBits;
    end
    fprintf('  Rate %2d Mbps (%-5s, r=%s): BER@10dB=%.3e | BER@16dB=%.3e | BER@22dB=%.3e\n', ...
        rate, cfg.mode.modType, cfg.mode.codeRate, ...
        berModes(ri, snrModes==10), berModes(ri, snrModes==16), berModes(ri, snrModes==22));
end

f2 = figure('Visible', figVis, 'Color', 'w', 'Position', [120 120 820 520]);
colors = lines(length(allRates));
markers = {'o','s','^','d','v','p','h','*'};
labels8 = cell(1, length(allRates));
for ri = 1:length(allRates)
    c = phy_config(allRates(ri));
    yPlot = berModes(ri, :);
    yPlot(yPlot == 0) = NaN; % Standard semilogy omits zero-error points
    semilogy(snrModes, yPlot, ['-' markers{ri}], 'Color', colors(ri,:), ...
        'LineWidth', 1.6, 'MarkerSize', 6, 'MarkerFaceColor', 'w'); hold on;
    labels8{ri} = sprintf('%2d Mbps (%s, r=%s)', c.mode.rateMbps, c.mode.modType, c.mode.codeRate);
end
grid on; ylim([1e-5 1]); xlim([0 26]);
xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
title('Lab 8: IEEE 802.11a Mode-Scheme Comparison (All 8 Rates, Float, Wiener EQ)');
legend(labels8, 'Location', 'southwest', 'FontSize', 8.5);
saveas(f2, fullfile(resDir, 'lab8_fig2_all_modes_float.png'));

%% 5. Figures 8.3 & 8.4: ZF vs. Wiener EQ at 64-QAM r=3/4 (54 Mbps) — Deliverables 4b & 4c
snrEq    = 0:2:26;
nFramesE = 30; % 240,000 bits/SNR
cfg54    = phy_config(54, 'precision', 'float', 'eqType', 'both', ...
    'useFrame', true, 'useScrambler', true, 'useInterleaver', true);

berZF     = zeros(size(snrEq));
berWiener = zeros(size(snrEq));
constZF   = [];
constW    = [];
constSnr  = 20;

rsEq = RandStream('mt19937ar', 'Seed', 880054);
eqPayloads = uint8(randi(rsEq, [0 255], 1000, nFramesE));

fprintf('\n--- Running ZF vs. Wiener Comparison (64-QAM, r=3/4, 54 Mbps, Float) ---\n');
for si = 1:length(snrEq)
    errZF = 0; errW = 0; totBits = 0;
    for fr = 1:nFramesE
        frame = build_ppdu_frame(eqPayloads(:, fr), cfg54);
        txOut = ofdm_tx(frame, cfg54);
        seed  = 54000 + 100 * si + fr;
        chOut = wireless_channel(txOut.txSignal, cfg54, snrEq(si), seed);
        rxOut = ofdm_rx(chOut, txOut, cfg54);
        errZF   = errZF   + rxOut.zfResult.numBitErr;
        errW    = errW    + rxOut.wienerResult.numBitErr;
        totBits = totBits + frame.numBits;
        if snrEq(si) == constSnr && fr <= 3
            constZF = [constZF; rxOut.eqSymsZF]; %#ok<AGROW>
            constW  = [constW;  rxOut.eqSymsWiener]; %#ok<AGROW>
        end
    end
    berZF(si)     = errZF / totBits;
    berWiener(si) = errW  / totBits;
end

fprintf('  SNR=18 dB: ZF BER=%.3e | Wiener BER=%.3e\n', berZF(snrEq==18), berWiener(snrEq==18));
fprintf('  SNR=20 dB: ZF BER=%.3e | Wiener BER=%.3e\n', berZF(snrEq==20), berWiener(snrEq==20));
fprintf('  SNR=22 dB: ZF BER=%.3e | Wiener BER=%.3e\n', berZF(snrEq==22), berWiener(snrEq==22));
fprintf('  SNR=24 dB: ZF BER=%.3e | Wiener BER=%.3e\n', berZF(snrEq==24), berWiener(snrEq==24));

f3 = figure('Visible', figVis, 'Color', 'w', 'Position', [140 140 760 480]);
yZF = berZF; yZF(yZF==0) = NaN;
yW  = berWiener; yW(yW==0) = NaN;
semilogy(snrEq, yZF, '-rs', 'LineWidth', 1.8, 'MarkerSize', 6, 'MarkerFaceColor', 'w'); hold on;
semilogy(snrEq, yW,  '-bo', 'LineWidth', 1.8, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
grid on; ylim([1e-5 1]); xlim([0 26]);
xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
title('Lab 8 (Deliverable 4b): ZF vs. Wiener Equalization (64-QAM, r=3/4, 54 Mbps, Float)');
legend('Zero-Forcing (ZF)', 'Wiener (LMMSE) + CSI-Weighted LLR', 'Location', 'southwest');
saveas(f3, fullfile(resDir, 'lab8_fig3_zf_vs_wiener_64qam.png'));

% Ideal 64-QAM constellation grid for overlay
pam64 = [-7 -5 -3 -1 1 3 5 7] / sqrt(42);
[Ig, Qg] = meshgrid(pam64, pam64);
ideal64  = Ig(:) + 1j * Qg(:);

f4 = figure('Visible', figVis, 'Color', 'w', 'Position', [160 160 980 450]);
subplot(1,2,1);
scatter(real(constZF), imag(constZF), 8, [0.85 0.25 0.15], 'filled', 'MarkerFaceAlpha', 0.35); hold on;
plot(real(ideal64), imag(ideal64), 'ko', 'MarkerSize', 5, 'LineWidth', 1.1);
grid on; axis equal; xlim([-1.5 1.5]); ylim([-1.5 1.5]);
xlabel('In-Phase (I)'); ylabel('Quadrature (Q)');
title(sprintf('ZF Equalized 64-QAM (SNR = %d dB)', constSnr));
legend('ZF Symbols', 'Ideal 64-QAM', 'Location', 'northeast');

subplot(1,2,2);
scatter(real(constW), imag(constW), 8, [0.10 0.45 0.78], 'filled', 'MarkerFaceAlpha', 0.35); hold on;
plot(real(ideal64), imag(ideal64), 'ko', 'MarkerSize', 5, 'LineWidth', 1.1);
grid on; axis equal; xlim([-1.5 1.5]); ylim([-1.5 1.5]);
xlabel('In-Phase (I)'); ylabel('Quadrature (Q)');
title(sprintf('Wiener Equalized 64-QAM (SNR = %d dB)', constSnr));
legend('Wiener Symbols', 'Ideal 64-QAM', 'Location', 'northeast');
saveas(f4, fullfile(resDir, 'lab8_fig4_constellation_zf_vs_wiener_64qam.png'));

save(fullfile(resDir, 'lab8_metrics.mat'), 'allRates', 'snrModes', 'berModes', ...
    'snrEq', 'berZF', 'berWiener', 'H_magDb', 'f_MHz');
fprintf('\n[DONE] Lab 8 complete. Figures & metrics saved to: %s\n', resDir);
