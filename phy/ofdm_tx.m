function txOut = ofdm_tx(frame, cfg)
%OFDM_TX Unified IEEE 802.11a OFDM transmitter (Floating-Point & Fixed-Point).
%   txOut = ofdm_tx(frame, cfg)
%   Supports:
%     - cfg.precision = 'float' | 'fixed' (sfix WL/FL quantization + clip telemetry)
%     - cfg.useFrame  = true (STS + LTS + SIGNAL + DATA) | false (DATA symbols only)
%     - cfg.useScrambler, cfg.useInterleaver toggles
%   Uses unitary 64-pt IFFT (ifft * sqrt(64)) so time-domain RMS ~ sqrt(52/64) = 0.901
%   across STS, LTS, SIGNAL, and DATA, giving hardware-optimal fixed-point dynamic range.

    isFixed = strcmpi(cfg.precision, 'fixed');
    N_FFT   = cfg.N_FFT;
    N_CP    = cfg.N_CP;
    WL      = cfg.fxp.WL;
    FL_sym  = cfg.fxp.FL_sym;
    FL_data = cfg.fxp.FL_data;
    fm      = cfg.fxp.fm;

    txClipCount = 0;
    txSampCount = 0;

    % ------------------------------------------------------------------
    % 1. Preamble & SIGNAL Field (when full 802.11a PPDU framing enabled)
    % ------------------------------------------------------------------
    if cfg.useFrame
        preambleWave = frame.preamble.fullPreamble; % 320 samples (STS 160 + LTS 160)
        if isFixed
            [preambleWave, cPre] = quantComplex(preambleWave, WL, FL_data, fm);
            txClipCount = txClipCount + cPre;
            txSampCount = txSampCount + 2 * length(preambleWave);
        end

        % SIGNAL: 24 bits -> Rate-1/2 FEC (48b) -> Interleave -> BPSK -> 1 OFDM sym (80 samp)
        sigCoded = fec_codec(frame.signalBits, cfg.signalMode, cfg, 'encode');
        if cfg.useInterleaver
            sigInter = interleaver_80211a(sigCoded, 48, 1, 'interleave');
        else
            sigInter = sigCoded;
        end
        sigSyms = qam_modem(sigInter, 'BPSK', 'map');
        if isFixed
            sigSyms = quantComplex(sigSyms, WL, FL_sym, fm);
        end

        sigGrid = zeros(N_FFT, 1);
        sigGrid(cfg.dataBins)  = double(sigSyms);
        sigGrid(cfg.pilotBins) = cfg.pilotVals;
        sigTime = ifft(sigGrid, N_FFT) * sqrt(N_FFT);
        if isFixed
            [sigTime, cSig] = quantComplex(sigTime, WL, FL_data, fm);
            txClipCount = txClipCount + cSig;
            txSampCount = txSampCount + 2 * length(sigTime);
        end
        sigWave = [sigTime(end - N_CP + 1 : end); sigTime]; % 80 samples
    else
        preambleWave = [];
        sigWave      = [];
    end

    % ------------------------------------------------------------------
    % 2. DATA Field: Scrambler -> FEC/Puncturing -> Interleaver -> QAM -> IFFT+CP
    % ------------------------------------------------------------------
    dataBitsIn = frame.dataFieldBits;
    if cfg.useScrambler
        scrambled = scrambler_80211a(dataBitsIn, cfg.scramblerSeed);
        % IEEE 802.11a Sec. 17.3.5.2: re-zero ONLY the 6 tail bits; leave N_pad bits
        % scrambled so the last OFDM symbol stays whitened (avoids coherent PAPR spikes).
        scrambled(frame.numBits + 1 : frame.numBits + cfg.tailBits) = 0;
    else
        scrambled = dataBitsIn;
    end

    codedBits = fec_codec(scrambled, frame.mode, cfg, 'encode');
    if cfg.useInterleaver
        interBits = interleaver_80211a(codedBits, frame.mode.N_CBPS, frame.mode.N_BPSC, 'interleave');
    else
        interBits = codedBits;
    end

    dataSyms = qam_modem(interBits, frame.mode.modType, 'map');
    if isFixed
        dataSyms = quantComplex(dataSyms, WL, FL_sym, fm);
    end

    % Map 48 data symbols + 4 pilots into 64-subcarrier grid per OFDM symbol
    dataGrid = zeros(N_FFT, frame.N_sym);
    dataGrid(cfg.dataBins,  :) = reshape(double(dataSyms), cfg.N_SD, frame.N_sym);
    dataGrid(cfg.pilotBins, :) = repmat(cfg.pilotVals, 1, frame.N_sym);

    % Unitary 64-pt IFFT (preserve float copy for SQNR / PAPR telemetry)
    dataTimeFloat = ifft(dataGrid, N_FFT, 1) * sqrt(N_FFT);
    if isFixed
        [dataTimeFi, cData] = quantComplex(dataTimeFloat, WL, FL_data, fm);
        dataTime    = double(dataTimeFi);
        txClipCount = txClipCount + cData;
        txSampCount = txSampCount + 2 * numel(dataTime);
        qErr        = dataTime - dataTimeFloat;
        txSqnrDb    = 10 * log10(mean(abs(dataTimeFloat(:)).^2) / max(mean(abs(qErr(:)).^2), 1e-18));
    else
        dataTime = dataTimeFloat;
        txSqnrDb = Inf;
    end

    dataTimeCP = [dataTime(end - N_CP + 1 : end, :); dataTime]; % [80 x N_sym]
    dataWave   = dataTimeCP(:);

    % PAPR per OFDM DATA symbol (in dB)
    symPow    = abs(dataTimeFloat).^2;
    paprPerSym = 10 * log10(max(symPow, [], 1) ./ max(mean(symPow, 1), 1e-12));
    framePapr  = 10 * log10(max(abs(dataTimeFloat(:)).^2) / max(mean(abs(dataTimeFloat(:)).^2), 1e-12));

    % Assemble full time-domain baseband waveform
    txSignal = [double(preambleWave); double(sigWave); double(dataWave)];

    txOut = struct( ...
        'txSignal',     txSignal, ...
        'frame',        frame, ...
        'cfg',          cfg, ...
        'preambleLen',  length(preambleWave), ...
        'signalLen',    length(sigWave), ...
        'numDataSym',   frame.N_sym, ...
        'codedBits',    codedBits, ...
        'dataSyms',     double(dataSyms), ...
        'paprPerSymDb', paprPerSym(:), ...
        'framePaprDb',  framePapr, ...
        'txClipCount',  txClipCount, ...
        'txClipRate',   txClipCount / max(txSampCount, 1), ...
        'txSqnrDb',     txSqnrDb);
end

function [zOut, nClip] = quantComplex(x, WL, FL, fm)
    maxVal = 2^(WL - FL - 1) - 2^(-FL);
    minVal = -2^(WL - FL - 1);
    xr = real(double(x));
    xi = imag(double(x));
    nClip = sum(xr(:) > maxVal | xr(:) < minVal) + sum(xi(:) > maxVal | xi(:) < minVal);
    zOut = double(fi(double(x), 1, WL, FL, fm));
end
