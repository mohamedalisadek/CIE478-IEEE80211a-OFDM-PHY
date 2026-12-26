function rxOut = ofdm_rx(chOut, txOut, cfg)
%OFDM_RX Unified IEEE 802.11a OFDM receiver (Floating-Point & Fixed-Point).
%   rxOut = ofdm_rx(chOut, txOut, cfg)
%   Executes:
%     1. ADC quantization (fixed mode)
%     2. STS coarse + 2-symbol LTS fine timing sync (when useFrame & syncMode='preamble')
%     3. 2-symbol averaged LS channel estimation H_hat[k] & blind LTS noise variance est.
%     4. SIGNAL header decode & even-parity validation (BPSK, r=1/2)
%     5. ZF and/or Unbiased Wiener (LMMSE) equalization + |H_hat|^2 LLR weighting
%     6. Max-Log soft LLR demap -> Deinterleave -> Viterbi ('unquant' or 6-b 'soft') -> Descramble

    isFixed = strcmpi(cfg.precision, 'fixed');
    N_FFT   = cfg.N_FFT;
    N_CP    = cfg.N_CP;
    N_SYM   = cfg.N_SYM;
    WL      = cfg.fxp.WL;
    FL_data = cfg.fxp.FL_data;
    fm      = cfg.fxp.fm;

    rxSignal = double(chOut.rxSignal(:));
    H_true   = chOut.H_true(:);
    frame    = txOut.frame;

    % 1. RX ADC Quantization (Fixed-Point Mode)
    adcClipCount = 0;
    adcSampCount = 2 * length(rxSignal);
    if isFixed
        [rxSignal, adcClipCount] = quantComplex(rxSignal, WL, FL_data, fm);
    end

    % 2. Synchronization, Channel Estimation & Noise Variance Estimation
    timingOffset = chOut.leadZeros;
    noiseVarEst  = chOut.noiseVar;

    if cfg.useFrame
        stsLen = frame.preamble.stsLen; % 160
        ltsLen = frame.preamble.ltsLen; % 160
        gi2Len = cfg.N_GI2;             % 32

        if strcmpi(cfg.syncMode, 'preamble')
            timingOffset = detectFrameStart(rxSignal, frame.preamble, stsLen, gi2Len, N_FFT);
        end

        % Extract the two 64-sample LTS symbols T1 and T2
        lts1Start = timingOffset + stsLen + gi2Len + 1;
        lts2Start = lts1Start + N_FFT;
        if lts2Start + N_FFT - 1 <= length(rxSignal) && strcmpi(cfg.channelEstMode, 'lts')
            L1 = fft(rxSignal(lts1Start : lts1Start + N_FFT - 1), N_FFT) / sqrt(N_FFT);
            L2 = fft(rxSignal(lts2Start : lts2Start + N_FFT - 1), N_FFT) / sqrt(N_FFT);
            if isFixed
                L1 = quantComplex(L1, WL, FL_data, fm);
                L2 = quantComplex(L2, WL, FL_data, fm);
            end
            L_avg = 0.5 * (L1 + L2);
            H_est = ones(N_FFT, 1);
            L_ref = frame.preamble.L_seq;
            nz    = (L_ref ~= 0);
            % Since L_ref in {-1, +1}, division is sign-flip only (zero hardware divider!)
            H_est(cfg.activeBins(nz)) = L_avg(cfg.activeBins(nz)) ./ L_ref(nz);

            % Blind LTS noise-variance estimate: E[|L1[k] - L2[k]|^2] = 2 * sigma_w^2
            if strcmpi(cfg.noiseEstMode, 'lts')
                diffL = L1(cfg.activeBins(nz)) - L2(cfg.activeBins(nz));
                noiseVarEst = mean(abs(diffL).^2) / 2;
            end
        else
            H_est = H_true;
        end
        sigStart = timingOffset + stsLen + ltsLen + 1;
    else
        % Unframed mode (Lab 8 oracle baseline)
        H_est    = H_true;
        sigStart = timingOffset + 1;
    end

    if isFixed
        H_est = quantComplex(H_est, WL, FL_data, fm);
    end

    % 3. Equalizer Weights (ZF & Wiener / LMMSE)
    W_zf     = conj(H_est) ./ (abs(H_est).^2 + 1e-12);
    W_wiener = conj(H_est) ./ (abs(H_est).^2 + max(noiseVarEst, 0) + 1e-12);
    if isFixed
        W_zf     = quantComplex(W_zf, WL, FL_data, fm);
        W_wiener = quantComplex(W_wiener, WL, FL_data, fm);
    end

    % 4. Decode SIGNAL Header (when full PPDU frame enabled)
    signalOk     = true;
    rxMode       = frame.mode;
    rxLengthByte = frame.numBytes;

    if cfg.useFrame
        sigEnd = sigStart + N_SYM - 1;
        if sigEnd > length(rxSignal)
            rxSignal(end + 1 : sigEnd) = 0;
        end
        sigGrid = fft(rxSignal(sigStart + N_CP : sigEnd), N_FFT) / sqrt(N_FFT);
        if isFixed
            sigGrid = quantComplex(sigGrid, WL, FL_data, fm);
        end

        if strcmpi(cfg.eqType, 'zf')
            W_sig = W_zf;
            sigEq = sigGrid .* W_sig;
            sigSyms = sigEq(cfg.dataBins);
            sigLLR  = qam_modem(sigSyms, 'BPSK', 'demap_soft');
        else
            W_sig = W_wiener;
            sigEq = sigGrid .* W_sig;
            muSig = max(real(W_sig(cfg.dataBins) .* H_est(cfg.dataBins)), 1e-4);
            sigSyms = sigEq(cfg.dataBins) ./ muSig;
            sigLLR  = qam_modem(sigSyms, 'BPSK', 'demap_soft') .* (abs(H_est(cfg.dataBins)).^2);
        end
        if cfg.useInterleaver
            sigLLR = interleaver_80211a(sigLLR, 48, 1, 'deinterleave');
        end
        sigDecoded = fec_codec(sigLLR, cfg.signalMode, cfg, 'decode');
        [decMode, decLen, signalOk] = parseSignalField(sigDecoded, cfg);
        if signalOk
            rxMode       = decMode;
            rxLengthByte = decLen;
        end
        dataStart = sigEnd + 1;
    else
        dataStart = sigStart;
    end

    % 5. Extract & FFT DATA OFDM Symbols
    numDataSym = frame.N_sym;
    dataEnd    = dataStart + numDataSym * N_SYM - 1;
    if dataEnd > length(rxSignal)
        rxSignal(end + 1 : dataEnd) = 0;
    end
    dataMatCP = reshape(rxSignal(dataStart : dataEnd), N_SYM, numDataSym);
    dataGrid  = fft(dataMatCP(N_CP + 1 : end, :), N_FFT, 1) / sqrt(N_FFT);
    if isFixed
        dataGrid = quantComplex(dataGrid, WL, FL_data, fm);
    end
    rawDataSyms = dataGrid(cfg.dataBins, :);

    % 6. Equalize & Decode DATA (ZF, Wiener, or Both)
    eqMode = lower(cfg.eqType);
    outZF     = [];
    outWiener = [];
    symsZF     = [];
    symsWiener = [];

    if strcmp(eqMode, 'zf') || strcmp(eqMode, 'both')
        eqGridZF = dataGrid .* W_zf;
        if isFixed, eqGridZF = quantComplex(eqGridZF, WL, FL_data, fm); end
        symsZF = eqGridZF(cfg.dataBins, :);
        outZF  = decodeDataBranch(symsZF(:), [], [], frame, cfg, isFixed, WL, FL_data, fm);
    end

    if strcmp(eqMode, 'wiener') || strcmp(eqMode, 'both')
        eqGridW = dataGrid .* W_wiener;
        if isFixed, eqGridW = quantComplex(eqGridW, WL, FL_data, fm); end
        symsWiener = eqGridW(cfg.dataBins, :);
        muData = repmat(real(W_wiener(cfg.dataBins) .* H_est(cfg.dataBins)), 1, numDataSym);
        h2Data = repmat(abs(H_est(cfg.dataBins)).^2, 1, numDataSym);
        outWiener = decodeDataBranch(symsWiener(:), muData(:), h2Data(:), frame, cfg, isFixed, WL, FL_data, fm);
    end

    if strcmp(eqMode, 'zf')
        primary    = outZF;
        primaryEq  = symsZF(:);
    else
        primary    = outWiener;
        primaryEq  = symsWiener(:);
    end

    rxOut = struct( ...
        'rxBits',        primary.rxBits, ...
        'rxBytes',       primary.rxBytes, ...
        'numBitErr',     primary.numBitErr, ...
        'numByteErr',    primary.numByteErr, ...
        'ber',           primary.ber, ...
        'rawSyms',       rawDataSyms(:), ...
        'eqSyms',        primaryEq, ...
        'eqSymsZF',      symsZF(:), ...
        'eqSymsWiener',  symsWiener(:), ...
        'zfResult',      outZF, ...
        'wienerResult',  outWiener, ...
        'H_est',         H_est, ...
        'H_true',        H_true, ...
        'noiseVarEst',   noiseVarEst, ...
        'signalOk',      signalOk, ...
        'rxMode',        rxMode, ...
        'rxLengthBytes', rxLengthByte, ...
        'timingOffset',  timingOffset, ...
        'timingErr',     timingOffset - chOut.leadZeros, ...
        'adcClipCount',  adcClipCount, ...
        'adcClipRate',   adcClipCount / max(adcSampCount, 1));
end

function dec = decodeDataBranch(eqSyms, muVec, snrWeights, frame, cfg, isFixed, WL, FL_data, fm)
    % Unbias Wiener shrinkage before QAM soft LLR slicing
    if ~isempty(muVec)
        symsUnbiased = eqSyms ./ max(muVec, 1e-4);
    else
        symsUnbiased = eqSyms;
    end
    if isFixed
        symsUnbiased = quantComplex(symsUnbiased, WL, FL_data, fm);
    end

    rxLLR = qam_modem(symsUnbiased, frame.mode.modType, 'demap_soft');
    if ~isempty(snrWeights)
        rxLLR = rxLLR .* repelem(snrWeights, frame.mode.N_BPSC);
    end
    if isFixed
        rxLLR = double(fi(rxLLR, 1, WL, FL_data, fm));
    end

    if cfg.useInterleaver
        rxDeint = interleaver_80211a(rxLLR, frame.mode.N_CBPS, frame.mode.N_BPSC, 'deinterleave');
    else
        rxDeint = rxLLR;
    end

    % Use 'term' when final bits are zeros (N_pad==0 or unscrambled), else 'trunc'
    % (when N_pad > 0 bits after the 6 zero tail bits are scrambled per IEEE 802.11a Sec. 17.3.5.2)
    if frame.N_pad == 0 || ~cfg.useScrambler
        opMode = 'term';
    else
        opMode = 'trunc';
    end
    rxCodedDec = fec_codec(rxDeint, frame.mode, cfg, 'decode', [], opMode);

    if cfg.useScrambler
        rxDescr = scrambler_80211a(rxCodedDec(1:frame.numBits), cfg.scramblerSeed);
    else
        rxDescr = rxCodedDec(1:frame.numBits);
    end

    rxBits     = rxDescr(1:frame.numBits);
    numBitErr  = sum(rxBits ~= frame.payloadBits);
    ber        = numBitErr / frame.numBits;
    rxBytes    = bitsToBytes(rxBits);
    numByteErr = sum(rxBytes ~= frame.payloadBytes);

    dec = struct( ...
        'rxBits',     rxBits, ...
        'rxBytes',    rxBytes, ...
        'numBitErr',  numBitErr, ...
        'numByteErr', numByteErr, ...
        'ber',        ber);
end

function [mode, lengthBytes, ok] = parseSignalField(sigBits, cfg)
    ok = false;
    mode = cfg.mode;
    lengthBytes = 0;
    if length(sigBits) < 18, return; end

    parityRx   = sigBits(18);
    parityCalc = mod(sum(sigBits(1:17)), 2);
    if parityRx ~= parityCalc, return; end

    rBits = sigBits(1:4).';
    lengthBytes = sum(double(sigBits(6:17).') .* (2.^(0:11)));
    if lengthBytes < 1 || lengthBytes > 4095, return; end

    for idx = 1:size(cfg.rateTable, 1)
        if isequal(cfg.rateTable{idx, 2}, rBits)
            tmpCfg = phy_config(cfg.rateTable{idx, 1});
            mode = tmpCfg.mode;
            ok = true;
            return;
        end
    end
end

function offset = detectFrameStart(rxSignal, preamble, stsLen, gi2Len, N_FFT)
    % Step 1: Coarse packet detection via STS lag-16 Schmidl-Cox autocorrelation
    L = 16; win = 48;
    nMax = min(length(rxSignal) - L - win, stsLen + gi2Len + 2 * N_FFT);
    if nMax < 1
        offset = 0;
        return;
    end

    P = zeros(nMax, 1);
    R = zeros(nMax, 1);
    for n = 1:nMax
        s1 = rxSignal(n : n + win - 1);
        s2 = rxSignal(n + L : n + L + win - 1);
        P(n) = sum(conj(s1) .* s2);
        R(n) = sum(abs(s2).^2) + 1e-12;
    end
    M = abs(P).^2 ./ (R.^2);
    % Lock onto the leading edge of the STS plateau (ignoring low-energy leading silence)
    validMask = (M >= 0.70 * max(M)) & (R >= 0.15 * max(R));
    firstHit  = find(validMask, 1, 'first');
    if isempty(firstHit)
        [~, firstHit] = max(M);
    end
    coarseOffset = max(0, firstHit - 1);

    % Step 2: Fine timing via 2-symbol LTS matched filter (unambiguously locks on T1, not T2)
    % Search backward by 104 samples to cover the entire 96-sample STS autocorrelation plateau
    lRef = preamble.l_time;
    expT1 = coarseOffset + stsLen + gi2Len + 1;
    sStart = max(1, expT1 - 104);
    sEnd   = min(length(rxSignal) - 2 * N_FFT + 1, expT1 + 48);
    if sEnd >= sStart
        bestVal = -1;
        bestIdx = expT1;
        for idx = sStart:sEnd
            c1 = abs(sum(rxSignal(idx : idx + N_FFT - 1) .* conj(lRef)));
            c2 = abs(sum(rxSignal(idx + N_FFT : idx + 2 * N_FFT - 1) .* conj(lRef)));
            if (c1 + c2) > bestVal
                bestVal = c1 + c2;
                bestIdx = idx;
            end
        end
        offset = max(0, bestIdx - 1 - stsLen - gi2Len);
    else
        offset = coarseOffset;
    end
end

function bytes = bitsToBytes(bits)
    b = double(bits(:));
    pad = mod(-length(b), 8);
    if pad > 0, b = [b; zeros(pad, 1)]; end
    mat = reshape(b, 8, []).';
    bytes = uint8(mat * (2.^(0:7)).');
end

function [zOut, nClip] = quantComplex(x, WL, FL, fm)
    maxVal = 2^(WL - FL - 1) - 2^(-FL);
    minVal = -2^(WL - FL - 1);
    xr = real(double(x));
    xi = imag(double(x));
    nClip = sum(xr(:) > maxVal | xr(:) < minVal) + sum(xi(:) > maxVal | xi(:) < minVal);
    zOut = double(fi(double(x), 1, WL, FL, fm));
end
