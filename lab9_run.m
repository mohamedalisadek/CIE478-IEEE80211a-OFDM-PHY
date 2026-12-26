%LAB9_RUN Lab 9: Frame Structure, Text-to-Bit Conversion & Random vs. Framed Text BER (Float).
%   1. Demonstrates ASCII text -> LSB-first binary -> 1000-B segmentation -> PPDU frame build.
%   2. Verifies noiseless recovery of test_file_1.txt across ALL 8 rates (Float, Deliv. 4a).
%   3. Compares bit statistics & TX PAPR CCDF: Random Binary vs. ASCII Text (Scrambler OFF/ON).
%   4. Compares Floating-Point BER on the SAME PPDU pipeline (Random Binary vs. Framed ASCII Text,
%      Scrambler OFF & ON, plus Unframed Oracle baseline) at 16-QAM 3/4 & 64-QAM 3/4.

clear; clc; close all;
rootDir  = fileparts(mfilename('fullpath'));
parentDir = fileparts(rootDir);
addpath(fullfile(rootDir, 'phy'));
resDir   = fullfile(rootDir, 'results');
if ~exist(resDir, 'dir'), mkdir(resDir); end
if usejava('desktop'), figVis = 'on'; else, figVis = 'off'; end

textFile = fullfile(rootDir, 'test_file_1.txt');
if ~exist(textFile, 'file')
    textFile = fullfile(parentDir, 'test_file_1.txt');
end
assert(exist(textFile, 'file') == 2, 'Missing test_file_1.txt in repo or parent folder.');

fprintf('=========================================================================\n');
fprintf(' LAB 9: FRAME STRUCTURE, TEXT CONVERSION & RANDOM vs. FRAMED BER (FLOAT)\n');
fprintf('=========================================================================\n\n');

%% 1. Text-to-Frame Conversion Walkthrough & Payload Bit-Bias Statistics
cfgDemo = phy_config(36, 'precision', 'float', 'eqType', 'wiener', ...
    'useFrame', true, 'useScrambler', true, 'useInterleaver', true);
[textFramesDemo, rawTextBytes, textInfo] = text_to_frames(textFile, cfgDemo);

rsStat = RandStream('mt19937ar', 'Seed', 9001);
randBytesStat = uint8(randi(rsStat, [0 255], length(rawTextBytes), 1));
[~, ~, randInfo] = text_to_frames(randBytesStat, cfgDemo);

f0 = textFramesDemo(1);
fprintf('--- Text-to-Frame Bit Conversion Walkthrough (test_file_1.txt) ---\n');
fprintf('  File size: %d bytes -> %d segments (1000 B each, final segment %d B)\n', ...
    textInfo.totalBytes, textInfo.numSegments, textFramesDemo(end).numBytes);
fprintf('  First 4 chars "%s" -> ASCII [%d %d %d %d]\n', ...
    char(f0.payloadBytes(1:4).'), f0.payloadBytes(1:4));
fprintf('  Byte 1 ("%c" = %d) LSB-first bits: [%s]\n', ...
    char(f0.payloadBytes(1)), f0.payloadBytes(1), num2str(f0.payloadBits(1:8).'));
fprintf('  24-bit SIGNAL (36 Mbps, 1000 B): RATE=[%s], R=%d, LEN=[%s], P=%d, TAIL=[%s]\n', ...
    num2str(f0.signalBits(1:4).'), f0.signalBits(5), num2str(f0.signalBits(6:17).'), ...
    f0.signalBits(18), num2str(f0.signalBits(19:24).'));
fprintf('  Frame samples @36 Mbps: STS(160) + LTS(160) + SIGNAL(80) + DATA(%d sym x 80 = %d) = %d samp\n', ...
    f0.N_sym, f0.N_sym * 80, 400 + f0.N_sym * 80);
fprintf('  Bit-1 probability: Random=%.4f (bit7=%.4f) | ASCII Text=%.4f (bit7=%.4f!)\n\n', ...
    randInfo.probOneAll, randInfo.probOneByBit(8), textInfo.probOneAll, textInfo.probOneByBit(8));

%% 2. Noiseless Full-File Recovery Across ALL 8 Rates (Floating-Point — Deliverable 4a)
fprintf('--- Deliverable 4a (Float): Noiseless test_file_1.txt Recovery (All 8 Rates) ---\n');
noiselessFloatPass = true(1, length(cfgDemo.allRates));
for ri = 1:length(cfgDemo.allRates)
    rate = cfgDemo.allRates(ri);
    cfgR = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', ...
        'useFrame', true, 'useScrambler', true, 'useInterleaver', true);
    framesR = text_to_frames(textFile, cfgR);
    totBitErr = 0; totByteErr = 0; sigOkCount = 0; maxTimErr = 0;
    for s = 1:length(framesR)
        txOut = ofdm_tx(framesR(s), cfgR);
        % Prepend 20 silent samples on first 3 segments to test STS/LTS packet detection
        leadZ = 20 * (s <= 3);
        chOut = wireless_channel(txOut.txSignal, cfgR, Inf, [], leadZ);
        rxOut = ofdm_rx(chOut, txOut, cfgR);
        totBitErr  = totBitErr  + rxOut.numBitErr;
        totByteErr = totByteErr + rxOut.numByteErr;
        sigOkCount = sigOkCount + double(rxOut.signalOk && rxOut.rxLengthBytes == framesR(s).numBytes);
        maxTimErr  = max(maxTimErr, abs(rxOut.timingErr));
    end
    noiselessFloatPass(ri) = (totBitErr == 0) && (totByteErr == 0) && (sigOkCount == length(framesR));
    fprintf('  Rate %2d Mbps (%-5s, r=%s): BitErr=%d, ByteErr=%d, SIGNAL=%d/%d, MaxSyncErr=%d -> %s\n', ...
        rate, cfgR.mode.modType, cfgR.mode.codeRate, totBitErr, totByteErr, ...
        sigOkCount, length(framesR), maxTimErr, string(noiselessFloatPass(ri)));
end
assert(all(noiselessFloatPass), 'Noiseless float text recovery failed!');

%% 3. Figure 9.1: Payload Bit Bias & PAPR CCDF (Random vs. ASCII Text, Scrambler OFF vs. ON)
cfgPaprOn  = phy_config(36, 'precision', 'float', 'useFrame', true, 'useScrambler', true,  'useInterleaver', true);
cfgPaprOff = phy_config(36, 'precision', 'float', 'useFrame', true, 'useScrambler', false, 'useInterleaver', true);
textFrames50 = text_to_frames(textFile, cfgPaprOn, 50);
rsPapr = RandStream('mt19937ar', 'Seed', 9090);
randFrames50 = text_to_frames(uint8(randi(rsPapr, [0 255], 50*1000, 1)), cfgPaprOn, 50);

paprRandOn  = []; paprTextOff = []; paprTextOn  = [];
for s = 1:50
    tR = ofdm_tx(randFrames50(s), cfgPaprOn);
    t0 = ofdm_tx(textFrames50(s), cfgPaprOff);
    t1 = ofdm_tx(textFrames50(s), cfgPaprOn);
    paprRandOn  = [paprRandOn;  tR.paprPerSymDb]; %#ok<AGROW>
    paprTextOff = [paprTextOff; t0.paprPerSymDb]; %#ok<AGROW>
    paprTextOn  = [paprTextOn;  t1.paprPerSymDb]; %#ok<AGROW>
end

paprGrid = 3:0.15:13;
ccdfRand = arrayfun(@(x) mean(paprRandOn  > x), paprGrid);
ccdfTOff = arrayfun(@(x) mean(paprTextOff > x), paprGrid);
ccdfTOn  = arrayfun(@(x) mean(paprTextOn  > x), paprGrid);
fprintf('\n--- PAPR Statistics (50 x 1000-B Frames, 36 Mbps) ---\n');
fprintf('  Max Symbol PAPR: Random=%.2f dB | ASCII Text (Scr OFF)=%.2f dB | ASCII Text (Scr ON)=%.2f dB\n', ...
    max(paprRandOn), max(paprTextOff), max(paprTextOn));

f1 = figure('Visible', figVis, 'Color', 'w', 'Position', [100 100 980 430]);
subplot(1,2,1);
b = bar(0:7, [randInfo.probOneByBit; textInfo.probOneByBit].', 'grouped');
b(1).FaceColor = [0.15 0.45 0.78]; b(2).FaceColor = [0.85 0.33 0.10];
grid on; ylim([0 1.05]); xlabel('Bit Position within Byte (0=LSB, 7=MSB)');
ylabel('Probability P(bit = 1)');
title('Payload Bit Statistics: Random Binary vs. ASCII Text');
legend('Random Binary', 'ASCII Text (test\_file\_1.txt)', 'Location', 'northeast');

subplot(1,2,2);
semilogy(paprGrid, max(ccdfRand, 1e-4), '-b',  'LineWidth', 1.8); hold on;
semilogy(paprGrid, max(ccdfTOff, 1e-4), '--r', 'LineWidth', 1.8);
semilogy(paprGrid, max(ccdfTOn,  1e-4), ':g',  'LineWidth', 2.0);
grid on; ylim([1e-3 1]); xlim([3 13]);
xlabel('PAPR Threshold \gamma_0 (dB)'); ylabel('CCDF: Pr(PAPR > \gamma_0)');
title('OFDM Symbol PAPR CCDF (36 Mbps, 16-QAM r=3/4)');
legend('Framed Random Binary', 'Framed ASCII Text (Scrambler OFF)', ...
    'Framed ASCII Text (Scrambler ON)', 'Location', 'southwest');
saveas(f1, fullfile(resDir, 'lab9_fig1_bitstats_and_papr.png'));

%% 4. Figure 9.2: Floating-Point BER — Random Binary vs. Frame-Structured Text (Same PPDU)
snrSweep = 0:2:26;
nFrames  = 30; % 30 x 1000 B = 240,000 bits per SNR point
testRates = [36, 54]; % 16-QAM r=3/4 & 64-QAM r=3/4

berFloatComp = struct();
fprintf('\n--- Running Float BER: Random Binary vs. Framed ASCII Text (Same PPDU) ---\n');

for idxR = 1:length(testRates)
    rate = testRates(idxR);
    cfgScrOn  = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', ...
        'useFrame', true, 'useScrambler', true, 'useInterleaver', true);
    cfgScrOff = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', ...
        'useFrame', true, 'useScrambler', false, 'useInterleaver', true);
    cfgOracle = phy_config(rate, 'precision', 'float', 'eqType', 'wiener', ...
        'useFrame', false, 'useScrambler', true, 'useInterleaver', true, ...
        'syncMode', 'ideal', 'channelEstMode', 'ideal', 'noiseEstMode', 'known');

    tFrames = text_to_frames(textFile, cfgScrOn, nFrames);
    rsB = RandStream('mt19937ar', 'Seed', 9900 + rate);
    rFrames = text_to_frames(uint8(randi(rsB, [0 255], nFrames*1000, 1)), cfgScrOn, nFrames);

    bRandPPDU = zeros(size(snrSweep));
    bTextOn   = zeros(size(snrSweep));
    bTextOff  = zeros(size(snrSweep));
    bUnframed = zeros(size(snrSweep));

    for si = 1:length(snrSweep)
        eR = 0; eT1 = 0; eT0 = 0; eU = 0; totB = 0;
        for fr = 1:nFrames
            seed = 70000 + 1000*idxR + 100*si + fr;
            % 1) Framed Random Binary (PPDU, Scrambler ON)
            txR = ofdm_tx(rFrames(fr), cfgScrOn);
            rxR = ofdm_rx(wireless_channel(txR.txSignal, cfgScrOn, snrSweep(si), seed), txR, cfgScrOn);
            % 2) Framed ASCII Text (PPDU, Scrambler ON)
            txT1 = ofdm_tx(tFrames(fr), cfgScrOn);
            rxT1 = ofdm_rx(wireless_channel(txT1.txSignal, cfgScrOn, snrSweep(si), seed), txT1, cfgScrOn);
            % 3) Framed ASCII Text (PPDU, Scrambler OFF)
            txT0 = ofdm_tx(tFrames(fr), cfgScrOff);
            rxT0 = ofdm_rx(wireless_channel(txT0.txSignal, cfgScrOff, snrSweep(si), seed), txT0, cfgScrOff);
            % 4) Unframed Random Oracle Reference (no preamble, ideal H)
            txU = ofdm_tx(rFrames(fr), cfgOracle);
            rxU = ofdm_rx(wireless_channel(txU.txSignal, cfgOracle, snrSweep(si), seed), txU, cfgOracle);

            eR  = eR  + rxR.numBitErr;
            eT1 = eT1 + rxT1.numBitErr;
            eT0 = eT0 + rxT0.numBitErr;
            eU  = eU  + rxU.numBitErr;
            totB = totB + rFrames(fr).numBits;
        end
        bRandPPDU(si) = eR  / totB;
        bTextOn(si)   = eT1 / totB;
        bTextOff(si)  = eT0 / totB;
        bUnframed(si) = eU  / totB;
    end

    tag = sprintf('r%d', rate);
    berFloatComp.(tag) = struct('rate', rate, 'snr', snrSweep, ...
        'randPPDU', bRandPPDU, 'textScrOn', bTextOn, 'textScrOff', bTextOff, 'unframedOracle', bUnframed);
    refSnr = 14 + 6 * (rate == 54);
    kS = find(snrSweep == refSnr);
    fprintf('  Rate %d Mbps @ SNR=%d dB: Unframed(Oracle)=%.3e | FramedRand=%.3e | FramedText(ScrON)=%.3e | FramedText(ScrOFF)=%.3e\n', ...
        rate, refSnr, bUnframed(kS), bRandPPDU(kS), bTextOn(kS), bTextOff(kS));
end

f2 = figure('Visible', figVis, 'Color', 'w', 'Position', [120 120 1020 450]);
titles = {'16-QAM, r=3/4 (36 Mbps) — Float', '64-QAM, r=3/4 (54 Mbps) — Float'};
for idxR = 1:2
    d = berFloatComp.(sprintf('r%d', testRates(idxR)));
    subplot(1,2,idxR);
    semilogy(d.snr, nz(d.randPPDU),       '-bo',  'LineWidth', 1.7, 'MarkerSize', 6, 'MarkerFaceColor', 'w'); hold on;
    semilogy(d.snr, nz(d.textScrOn),      '--gs', 'LineWidth', 1.7, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
    semilogy(d.snr, nz(d.textScrOff),     '-.r^', 'LineWidth', 1.6, 'MarkerSize', 6, 'MarkerFaceColor', 'w');
    semilogy(d.snr, nz(d.unframedOracle), ':kd',  'LineWidth', 1.5, 'MarkerSize', 5, 'MarkerFaceColor', 'w');
    grid on; ylim([1e-5 1]); xlim([0 26]);
    xlabel('Received SNR (dB)'); ylabel('Bit Error Rate (BER)');
    title(titles{idxR});
    legend('Framed Random (PPDU, Scr ON)', 'Framed ASCII Text (PPDU, Scr ON)', ...
        'Framed ASCII Text (PPDU, Scr OFF)', 'Unframed Random (Oracle H ref)', ...
        'Location', 'southwest', 'FontSize', 8);
end
saveas(f2, fullfile(resDir, 'lab9_fig2_rand_vs_framed_float.png'));

save(fullfile(resDir, 'lab9_metrics.mat'), 'textInfo', 'randInfo', 'noiselessFloatPass', ...
    'paprGrid', 'ccdfRand', 'ccdfTOff', 'ccdfTOn', 'berFloatComp');
fprintf('\n[DONE] Lab 9 complete. Figures & metrics saved to: %s\n', resDir);

function y = nz(x)
    y = x; y(y == 0) = NaN;
end
