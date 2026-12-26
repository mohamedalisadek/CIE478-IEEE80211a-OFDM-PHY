function chOut = wireless_channel(txSignal, cfg, snrDb, noiseSeed, leadZeros)
%WIRELESS_CHANNEL 4-tap frequency-selective indoor FIR channel + matched-seed AWGN.
%   chOut = wireless_channel(txSignal, cfg, snrDb, noiseSeed, leadZeros)
%   - Physical channel always executes in double precision (analog RF medium).
%   - Under unitary FFT (fft/sqrt(64)), frequency-domain noise variance equals
%     time-domain noise variance: noiseVarFreq == noiseVarTime.
%   - Passing an integer noiseSeed guarantees identical noise realizations across
%     Float vs. Fixed and ZF vs. Wiener comparisons.

    if nargin < 3 || isempty(snrDb),     snrDb     = Inf; end
    if nargin < 4,                       noiseSeed = [];  end
    if nargin < 5 || isempty(leadZeros), leadZeros = 0;   end

    x = double(txSignal(:));
    if leadZeros > 0
        x = [zeros(leadZeros, 1); x];
    end

    h        = cfg.h(:);
    rxClean  = filter(h, 1, x);
    H_true   = fft(h, cfg.N_FFT);
    % Measure active signal power (excluding optional leading silence)
    activeRx = rxClean(leadZeros + 1 : end);
    sigPower = mean(abs(activeRx).^2);

    if isinf(snrDb)
        noiseVar = 0;
        rxSignal = rxClean;
    else
        noiseVar = sigPower / (10^(snrDb / 10));
        if ~isempty(noiseSeed)
            rs = RandStream('mt19937ar', 'Seed', noiseSeed);
            w  = sqrt(noiseVar / 2) * (randn(rs, size(rxClean)) + 1j * randn(rs, size(rxClean)));
        else
            w  = sqrt(noiseVar / 2) * (randn(size(rxClean)) + 1j * randn(size(rxClean)));
        end
        rxSignal = rxClean + w;
    end

    chOut = struct( ...
        'rxSignal',     rxSignal, ...
        'H_true',       H_true, ...
        'noiseVar',     noiseVar, ... % Unitary FFT: noiseVarTime == noiseVarFreq
        'sigPower',     sigPower, ...
        'snrDb',        snrDb, ...
        'leadZeros',    leadZeros);
end
