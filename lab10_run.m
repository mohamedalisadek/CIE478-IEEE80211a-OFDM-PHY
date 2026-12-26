%LAB10_RUN Lab 10: Fixed-Point Pipeline, 2x2 BER Benchmark & Hardware Constraints.
%   1. Verifies noiseless recovery of test_file_1.txt in Fixed-Point (sfix16) across all 8 rates (Deliv. 4a).
%   2. Runs the 2x2 BER Matrix on the SAME PPDU pipeline (matched seeds):
%        {Random Binary, Frame-Structured ASCII Text} x {Floating-Point, Fixed-Point (sfix16)}
%      for 16-QAM r=3/4 (Deliv. 4d) & 64-QAM r=3/4 (including Scrambler OFF vs. ON clipping telemetry).
%   3. Compares All 8 Rates in Floating-Point vs. Fixed-Point sfix16 (Deliverables 4e & 4f).
%   4. Runs a Hardware Word-Length Sweep (16, 12, 10, 8 bits) quantifying BER, SQNR, & clipping
%      to justify fixed-point vs. floating-point hardware constraints.

clear; clc; close all;
rootDir   = fileparts(mfilename('fullpath'));
parentDir = fileparts(rootDir);
addpath(fullfile(rootDir, 'phy'));
resDir    = fullfile(rootDir, 'results');
if ~exist(resDir, 'dir'), mkdir(resDir); end
if usejava('desktop'), figVis = 'on'; else, figVis = 'off'; end

textFile = fullfile(rootDir, 'test_file_1.txt');
if ~exist(textFile, 'file')
    textFile = fullfile(parentDir, 'test_file_1.txt');
end
assert(exist(textFile, 'file') == 2, 'Missing test_file_1.txt in repo or parent folder.');

fprintf('=========================================================================\n');
fprintf(' LAB 10: FIXED-POINT PIPELINE, 2x2 BER MATRIX & HARDWARE CONSTRAINTS\n');
fprintf('=========================================================================\n\n');

%% 1. Noiseless Full-File Recovery Across ALL 8 Rates (Fixed-Point sfix16 — Deliverable 4a)
cfgRef = phy_config(36, 'precision', 'fixed');
allRates = cfgRef.allRates;
noiselessFixedPass = true(1, length(allRates));

fprintf('--- Deliverable 4a (Fixed sfix16): Noiseless test_file_1.txt Recovery (All 8 Rates) ---\n');
for ri = 1:length(allRates)
    rate = allRates(ri);
    cfgX = phy_config(rate, 'precision', 'fixed', 'wordLength', 16, 'softBits', 6, ...
        'eqType', 'wiener', 'useFrame', true, 'useScrambler', true, 'useInterleaver', true);
    framesR = text_to_frames(textFile, cfgX);
    totBitErr = 0; totByteErr = 0; sigOkCount = 0; sqnrList = zeros(length(framesR), 1);
    for s = 1:length(framesR)
        txOut = ofdm_tx(framesR(s), cfgX);
        chOut = wireless_channel(txOut.txSignal, cfgX, Inf);
        rxOut = ofdm_rx(chOut, txOut, cfgX);
        totBitErr  = totBitErr  + rxOut.numBitErr;
        totByteErr = totByteErr + rxOut.numByteErr;
        sigOkCount = sigOkCount + double(rxOut.signalOk && rxOut.rxLengthBytes == framesR(s).numBytes);
        sqnrList(s) = txOut.txSqnrDb;
    end
    noiselessFixedPass(ri) = (totBitErr == 0) && (totByteErr == 0) && (sigOkCount == length(framesR));
    fprintf('  Rate %2d Mbps (%-5s, r=%s): BitErr=%d, ByteErr=%d, SIGNAL=%d/%d, TX_SQNR=%.1f dB -> %s\n', ...
        rate, cfgX.mode.modType, cfgX.mode.codeRate, totBitErr, totByteErr, ...
        sigOkCount, length(framesR), mean(sqnrList), string(noiselessFixedPass(ri)));
end
assert(all(noiselessFixedPass), 'Noiseless fixed-point text recovery failed!');

%% 2. Figure 10.1: 2x2 BER Matrix — {Random, Framed ASCII Text} x {Float, Fixed sfix16}
%    Also covers Deliverable 4d (16-QAM r=3/4 Float vs. Fixed on same figure)
snrMat   = 0:2:26;
nFramesM = 20; % 160,000 bits/SNR
matRates = [36, 54]; % 16-QAM r=3/4 & 64-QAM r=3/4
matrix2x2 = struct();

fprintf('\n--- Running 2x2 BER Matrix: {Random, ASCII Text} x {Float, Fixed sfix16} ---\n');
for idxR = 1:length(matRates)
    rate = matRates(idxR);
    cfgF_On  = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', 'useFrame', true, 'useScrambler', true);
    cfgX_On  = phy_config(rate, 'precision', 'fixed', 'wordLength', 16, 'eqType', 'wiener', 'useFrame', true, 'useScrambler', true);
    cfgX_Off = phy_config(rate, 'precision', 'fixed', 'wordLength', 16, 'eqType', 'wiener', 'useFrame', true, 'useScrambler', false);

    tFrames = text_to_frames(textFile, cfgF_On, nFramesM);
    rsM = RandStream('mt19937ar', 'Seed', 10100 + rate);
    rFrames = text_to_frames(uint8(randi(rsM, [0 255], nFramesM*1000, 1)), cfgF_On, nFramesM);

    berRF = zeros(size(snrMat)); berRX = zeros(size(snrMat));
    berTF = zeros(size(snrMat)); berTX = zeros(size(snrMat)); berTXOff = zeros(size(snrMat));
    clipRandX = 0; clipTextOnX = 0; clipTextOffX = 0;

    for si = 1:length(snrMat)
        eRF = 0; eRX = 0; eTF = 0; eTX = 0; eTX0 = 0; totB = 0;
        for fr = 1:nFramesM
            seed = 80000 + 1000*idxR + 100*si + fr;

            % (1,1) Random Binary - Float
            txRF = ofdm_tx(rFrames(fr), cfgF_On);
            rxRF = ofdm_rx(wireless_channel(txRF.txSignal, cfgF_On, snrMat(si), seed), txRF, cfgF_On);
            % (1,2) Random Binary - Fixed (sfix16)
            txRX = ofdm_tx(rFrames(fr), cfgX_On);
            rxRX = ofdm_rx(wireless_channel(txRX.txSignal, cfgX_On, snrMat(si), seed), txRX, cfgX_On);
            % (2,1) Framed ASCII Text - Float (Scrambler ON)
            txTF = ofdm_tx(tFrames(fr), cfgF_On);
            rxTF = ofdm_rx(wireless_channel(txTF.txSignal, cfgF_On, snrMat(si), seed), txTF, cfgF_On);
            % (2,2) Framed ASCII Text - Fixed (sfix16, Scrambler ON)
            txTX = ofdm_tx(tFrames(fr), cfgX_On);
            rxTX = ofdm_rx(wireless_channel(txTX.txSignal, cfgX_On, snrMat(si), seed), txTX, cfgX_On);
            % (2,2b) Framed ASCII Text - Fixed (sfix16, Scrambler OFF)
            txTX0 = ofdm_tx(tFrames(fr), cfgX_Off);
            rxTX0 = ofdm_rx(wireless_channel(txTX0.txSignal, cfgX_Off, snrMat(si), seed), txTX0, cfgX_Off);

            eRF  = eRF  + rxRF.numBitErr;
            eRX  = eRX  + rxRX.numBitErr;
            eTF  = eTF  + rxTF.numBitErr;
            eTX  = eTX  + rxTX.numBitErr;
            eTX0 = eTX0 + rxTX0.numBitErr;
            totB = totB + rFrames(fr).numBits;

            if si == length(snrMat)
                clipRandX    = clipRandX    + txRX.txClipCount;
                clipTextOnX  = clipTextOnX  + txTX.txClipCount;
                clipTextOffX = clipTextOffX + txTX0.txClipCount;
            end
        end
        berRF(si) = eRF/totB; berRX(si) = eRX/totB;
        berTF(si) = eTF/totB; berTX(si) = eTX/totB; berTXOff(si) = eTX0/totB;
    end

    tag = sprintf('r%d', rate);
    matrix2x2.(tag) = struct('rate', rate, 'snr', snrMat, ...
        'randFloat', berRF, 'randFixed', berRX, ...
        'textFloat', berTF, 'textFixed', berTX, 'textFixedScrOff', berTXOff, ...
        'clipRandX', clipRandX, 'clipTextOnX', clipTextOnX, 'clipTextOffX', clipTextOffX);

    refSnr = 14 + 6*(rate == 54);
    kS = find(snrMat == refSnr);
    fprintf('  %d Mbps @ %d dB: Rand(F=%.2e, X=%.2e) | Text(F=%.2e, X=%.2e, X-NoScr=%.2e) | TX Clips: R=%d, T_On=%d, T_Off=%d\n', ...
        rate, refSnr, berRF(kS), berRX(kS), berTF(kS), berTX(kS), berTXOff(kS), ...
        clipRandX, clipTextOnX, clipTextOffX);
end

f1 = figure('Visible', figVis, 'Color', 'w', 'Position', [100 100 1040 460]);
subTitles = {'16-QAM, r=3/4 (36 Mbps) — Deliverable 4d & 2x2 Matrix', ...
             '64-QAM, r=3/4 (54 Mbps) — 2x2 Matrix'};
for idxR = 1:2
    d = matrix2x2.(sprintf('r%d', matRates(idxR)));
    subplot(1,2,idxR);
    semilogy(d.snr, nz(d.randFloat),       '-bo',  'LineWidth', 1.7, 'MarkerSize', 6, 'MarkerFaceColor', 'w'); hold on;
    semilogy(d.snr, nz(d.randFixed),       '--cs', 'LineWidth', 1.6, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
    semilogy(d.snr, nz(d.textFloat),       '-r^',  'LineWidth', 1.7, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
    semilogy(d.snr, nz(d.textFixed),       '--md', 'LineWidth', 1.6, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
    semilogy(d.snr, nz(d.textFixedScrOff), ':kv',  'LineWidth', 1.5, 'MarkerSize', 5, 'MarkerFaceColor', 'w');
    grid on; ylim([1e-5 1]); xlim([0 26]);
    xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
    title(subTitles{idxR});
    legend('Random — Float', 'Random — Fixed (sfix16)', ...
        'Framed Text — Float (Scr ON)', 'Framed Text — Fixed (sfix16, Scr ON)', ...
        'Framed Text — Fixed (sfix16, Scr OFF)', 'Location', 'southwest', 'FontSize', 7.8);
end
saveas(f1, fullfile(resDir, 'lab10_fig1_2x2_float_vs_fixed.png'));

%% 3. Figure 10.2: All 8 Rates — Float vs. Fixed (sfix16) on Framed ASCII Text (Delivs. 4e & 4f)
snrAll   = 0:2:26;
nFrames8 = 15; % 120,000 bits/SNR/rate
berAllFloat = zeros(length(allRates), length(snrAll));
berAllFixed = zeros(length(allRates), length(snrAll));

fprintf('\n--- Running All-8-Rates Float vs. Fixed Sweep on test_file_1.txt (Deliv. 4e & 4f) ---\n');
for ri = 1:length(allRates)
    rate = allRates(ri);
    cfgF = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', 'useFrame', true, 'useScrambler', true);
    cfgX = phy_config(rate, 'precision', 'fixed', 'wordLength', 16, 'eqType', 'wiener', 'useFrame', true, 'useScrambler', true);
    tFrames = text_to_frames(textFile, cfgF, nFrames8);

    for si = 1:length(snrAll)
        eF = 0; eX = 0; totB = 0;
        for fr = 1:nFrames8
            seed = 60000 + 1000*ri + 100*si + fr;
            txF = ofdm_tx(tFrames(fr), cfgF);
            rxF = ofdm_rx(wireless_channel(txF.txSignal, cfgF, snrAll(si), seed), txF, cfgF);
            txX = ofdm_tx(tFrames(fr), cfgX);
            rxX = ofdm_rx(wireless_channel(txX.txSignal, cfgX, snrAll(si), seed), txX, cfgX);
            eF   = eF   + rxF.numBitErr;
            eX   = eX   + rxX.numBitErr;
            totB = totB + tFrames(fr).numBits;
        end
        berAllFloat(ri, si) = eF / totB;
        berAllFixed(ri, si) = eX / totB;
    end
    fprintf('  Rate %2d Mbps: Float@14dB=%.2e vs Fixed@14dB=%.2e | Float@20dB=%.2e vs Fixed@20dB=%.2e\n', ...
        rate, berAllFloat(ri, snrAll==14), berAllFixed(ri, snrAll==14), ...
        berAllFloat(ri, snrAll==20), berAllFixed(ri, snrAll==20));
end

f2 = figure('Visible', figVis, 'Color', 'w', 'Position', [120 120 1080 480]);
colors8 = lines(length(allRates));
markers8 = {'o','s','^','d','v','p','h','*'};
labels8 = cell(1, length(allRates));
for ri = 1:length(allRates)
    c = phy_config(allRates(ri));
    labels8{ri} = sprintf('%2d Mbps (%s %s)', c.mode.rateMbps, c.mode.modType, c.mode.codeRate);
end

subplot(1,2,1);
for ri = 1:length(allRates)
    semilogy(snrAll, nz(berAllFloat(ri,:)), ['-' markers8{ri}], 'Color', colors8(ri,:), ...
        'LineWidth', 1.5, 'MarkerSize', 5.5, 'MarkerFaceColor', 'w'); hold on;
end
grid on; ylim([1e-5 1]); xlim([0 26]);
xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
title('Deliverable 4e: All 8 Rates — Floating-Point (Framed Text)');
legend(labels8, 'Location', 'southwest', 'FontSize', 7.8);

subplot(1,2,2);
for ri = 1:length(allRates)
    semilogy(snrAll, nz(berAllFixed(ri,:)), ['-' markers8{ri}], 'Color', colors8(ri,:), ...
        'LineWidth', 1.5, 'MarkerSize', 5.5, 'MarkerFaceColor', 'w'); hold on;
end
grid on; ylim([1e-5 1]); xlim([0 26]);
xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
title('Deliverable 4f: All 8 Rates — Fixed-Point sfix16 (Framed Text)');
legend(labels8, 'Location', 'southwest', 'FontSize', 7.8);
saveas(f2, fullfile(resDir, 'lab10_fig2_all_rates_float_vs_fixed.png'));

%% 4. Figure 10.3: Hardware Word-Length Sweep (16, 12, 10, 8 bits vs. Float) at 64-QAM r=3/4
wlList  = [16, 12, 10, 8];
snrWL   = 10:2:26;
nFrWL   = 15;
berWL   = zeros(length(wlList) + 1, length(snrWL)); % row 1 = Float, rows 2..5 = WL
sqnrWL  = zeros(1, length(wlList));

cfg54F = phy_config(54, 'precision', 'float', 'eqType', 'wiener', 'useFrame', true, 'useScrambler', true);
tFrWL  = text_to_frames(textFile, cfg54F, nFrWL);

fprintf('\n--- Running Fixed-Point Hardware Word-Length Sweep (64-QAM, r=3/4, 54 Mbps) ---\n');
for si = 1:length(snrWL)
    eF = 0; totB = 0;
    for fr = 1:nFrWL
        seed = 95000 + 100*si + fr;
        txF = ofdm_tx(tFrWL(fr), cfg54F);
        rxF = ofdm_rx(wireless_channel(txF.txSignal, cfg54F, snrWL(si), seed), txF, cfg54F);
        eF = eF + rxF.numBitErr; totB = totB + tFrWL(fr).numBits;
    end
    berWL(1, si) = eF / totB;
end

for wi = 1:length(wlList)
    wl   = wlList(wi);
    sb   = min(6, max(3, wl - 4));
    cfgW = phy_config(54, 'precision', 'fixed', 'wordLength', wl, 'softBits', sb, ...
        'eqType', 'wiener', 'useFrame', true, 'useScrambler', true);
    sqAcc = 0;
    for si = 1:length(snrWL)
        eX = 0; totB = 0;
        for fr = 1:nFrWL
            seed = 95000 + 100*si + fr;
            txX = ofdm_tx(tFrWL(fr), cfgW);
            rxX = ofdm_rx(wireless_channel(txX.txSignal, cfgW, snrWL(si), seed), txX, cfgW);
            eX = eX + rxX.numBitErr; totB = totB + tFrWL(fr).numBits;
            if si == 1, sqAcc = sqAcc + txX.txSqnrDb; end
        end
        berWL(wi + 1, si) = eX / totB;
    end
    sqnrWL(wi) = sqAcc / nFrWL;
    fprintf('  sfix%2d (FL_data=%2d, soft=%db): TX_SQNR=%5.1f dB | BER@20dB=%.3e | BER@24dB=%.3e\n', ...
        wl, cfgW.fxp.FL_data, sb, sqnrWL(wi), berWL(wi+1, snrWL==20), berWL(wi+1, snrWL==24));
end

f3 = figure('Visible', figVis, 'Color', 'w', 'Position', [140 140 960 430]);
subplot(1,2,1);
semilogy(snrWL, nz(berWL(1,:)), '-ko',  'LineWidth', 1.9, 'MarkerSize', 6, 'MarkerFaceColor', 'w'); hold on;
stylesWL = {'--bs', '-.g^', '-md', ':rv'};
legWL = {'Floating-Point (64-b IEEE-754)'};
for wi = 1:length(wlList)
    semilogy(snrWL, nz(berWL(wi+1,:)), stylesWL{wi}, 'LineWidth', 1.6, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
    legWL{end+1} = sprintf('Fixed sfix%d (SQNR=%.1f dB)', wlList(wi), sqnrWL(wi)); %#ok<AGROW>
end
grid on; ylim([1e-5 1]); xlim([10 26]);
xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
title('Hardware Precision Sweep: 64-QAM, r=3/4 (54 Mbps)');
legend(legWL, 'Location', 'southwest', 'FontSize', 8);

subplot(1,2,2);
wlCats = categorical({'sfix8','sfix10','sfix12','sfix16'}, {'sfix8','sfix10','sfix12','sfix16'});
sqnrAsc = fliplr(sqnrWL);
bar(wlCats, sqnrAsc, 'FaceColor', [0.08 0.45 0.45]);
grid on; ylabel('TX Quantization SQNR (dB)');
title('Fixed-Point Word Length vs. Datapath SQNR');
ylim([0 95]);
for k = 1:length(sqnrAsc)
    text(k, sqnrAsc(k) + 3, sprintf('%.1f dB', sqnrAsc(k)), ...
        'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'FontSize', 9);
end
saveas(f3, fullfile(resDir, 'lab10_fig3_hardware_wordlength_sweep.png'));

save(fullfile(resDir, 'lab10_metrics.mat'), 'noiselessFixedPass', 'matrix2x2', ...
    'allRates', 'snrAll', 'berAllFloat', 'berAllFixed', 'wlList', 'snrWL', 'berWL', 'sqnrWL');
fprintf('\n[DONE] Lab 10 complete. Figures & metrics saved to: %s\n', resDir);

function y = nz(x)
    y = x; y(y == 0) = NaN;
end
