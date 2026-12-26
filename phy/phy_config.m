function cfg = phy_config(rateMbps, varargin)
%PHY_CONFIG Central configuration for IEEE 802.11a OFDM PHY (Labs 8, 9 & 10).
%   cfg = phy_config(rateMbps) returns parameters for one of the 8 standard
%   data rates: 6, 9, 12, 18, 24, 36, 48, or 54 Mbps (default: 36 Mbps).
%   Optional Name-Value pairs override toggles:
%     'precision'      : 'float' (default) | 'fixed'
%     'eqType'         : 'wiener' (default) | 'zf' | 'both'
%     'useFrame'       : true (default) | false (raw unframed DATA only)
%     'useScrambler'   : true (default) | false
%     'useInterleaver' : true (default) | false
%     'syncMode'       : 'preamble' (default) | 'ideal'
%     'channelEstMode' : 'lts' (default) | 'ideal'
%     'noiseEstMode'   : 'lts' (default) | 'known'
%     'wordLength'     : 16 (default) | 12 | 10 | 8 (fixed-point total bits)
%     'softBits'       : 6 (default, Viterbi soft-decision bit width)

    if nargin < 1 || isempty(rateMbps)
        rateMbps = 36;
    end

    % IEEE 802.11a Table 78 / Handout Table 2: all 8 supported modes
    % Columns: {RateMbps, RateBits(R1..R4), ModType, CodeRate, N_BPSC, N_CBPS, N_DBPS, K_mod, d_min, d_free}
    rateTable = { ...
         6, [1 1 0 1], 'BPSK',  '1/2', 1,  48,  24, 1,           2.0,           10; ...
         9, [1 1 1 1], 'BPSK',  '3/4', 1,  48,  36, 1,           2.0,            5; ...
        12, [0 1 0 1], 'QPSK',  '1/2', 2,  96,  48, 1/sqrt(2),   2/sqrt(2),     10; ...
        18, [0 1 1 1], 'QPSK',  '3/4', 2,  96,  72, 1/sqrt(2),   2/sqrt(2),      5; ...
        24, [1 0 0 1], '16QAM', '1/2', 4, 192,  96, 1/sqrt(10),  2/sqrt(10),    10; ...
        36, [1 0 1 1], '16QAM', '3/4', 4, 192, 144, 1/sqrt(10),  2/sqrt(10),     5; ...
        48, [0 0 0 1], '64QAM', '2/3', 6, 288, 192, 1/sqrt(42),  2/sqrt(42),     6; ...
        54, [0 0 1 1], '64QAM', '3/4', 6, 288, 216, 1/sqrt(42),  2/sqrt(42),     5  ...
    };

    idx = find([rateTable{:, 1}] == rateMbps, 1);
    if isempty(idx)
        error('phy_config:InvalidRate', ...
            'Unsupported IEEE 802.11a rate %g Mbps. Choose from [6,9,12,18,24,36,48,54].', rateMbps);
    end

    cfg.rateTable = rateTable;
    cfg.allRates  = [rateTable{:, 1}];
    cfg.mode = buildModeStruct(rateTable(idx, :));
    cfg.signalMode = buildModeStruct(rateTable(1, :)); % SIGNAL is always BPSK 1/2 (6 Mbps)

    % OFDM Geometry (20 MHz, 64-pt unitary FFT, 16-sample CP = 0.8 us)
    cfg.N_FFT    = 64;
    cfg.N_CP     = 16;
    cfg.N_GI2    = 32;
    cfg.N_SYM    = 80;
    cfg.N_SD     = 48;
    cfg.N_SP     = 4;
    cfg.fs       = 20e6;
    cfg.deltaF   = cfg.fs / cfg.N_FFT; % 312.5 kHz
    cfg.segBytes = 1000;

    % Subcarrier mapping: baseband offsets m in [-26, 26] -> 1-based MATLAB FFT bins
    cfg.dataFreqIdx   = [-26:-22, -20:-8, -6:-1, 1:6, 8:20, 22:26];
    cfg.pilotFreqIdx  = [-21, -7, 7, 21];
    cfg.activeFreqIdx = -26:26;
    cfg.dataBins      = mod(cfg.dataFreqIdx,   cfg.N_FFT) + 1;
    cfg.pilotBins     = mod(cfg.pilotFreqIdx,  cfg.N_FFT) + 1;
    cfg.activeBins    = mod(cfg.activeFreqIdx, cfg.N_FFT) + 1;
    cfg.pilotVals     = [1; 1; 1; -1];

    % FEC & Scrambler parameters (IEEE 802.11a Sec. 17.3.5)
    cfg.trellis       = poly2trellis(7, [133 171]);
    cfg.tailBits      = 6;
    cfg.viterbiTblen  = 35; % 5 * K = 35
    cfg.scramblerSeed = [1 0 1 1 1 0 1];

    % 4-Tap Indoor Frequency-Selective Channel (Handout, delay spread = 0.15 us < 0.8 us CP)
    cfg.h = [0.8208 + 0.2052j; 0.4104 + 0.1026j; 0.2052 + 0.2052j; 0.1026 + 0.1026j];

    % IEEE 802.11a Short & Long Training Sequences (unitary IFFT power = 52/64)
    cfg.preamble = buildPreambleTemplates(cfg);

    % Default Pipeline Toggles
    cfg.precision      = 'float';
    cfg.eqType         = 'wiener';
    cfg.useFrame       = true;
    cfg.useScrambler   = true;
    cfg.useInterleaver = true;
    cfg.syncMode       = 'preamble';
    cfg.channelEstMode = 'lts';
    cfg.noiseEstMode   = 'lts';
    cfg.strictSignal   = true;

    % Fixed-Point Hardware Budget (default: sfix16_En14 symbols, sfix16_En13 datapath, 6-b soft)
    wordLength = 16;
    softBits   = 6;

    % Parse Name-Value overrides
    for k = 1:2:numel(varargin)
        key = varargin{k};
        val = varargin{k + 1};
        switch lower(key)
            case 'precision',      cfg.precision      = lower(char(val));
            case 'eqtype',         cfg.eqType         = lower(char(val));
            case 'useframe',       cfg.useFrame       = logical(val);
            case 'usescrambler',   cfg.useScrambler   = logical(val);
            case 'useinterleaver', cfg.useInterleaver = logical(val);
            case 'syncmode',       cfg.syncMode       = lower(char(val));
            case 'channelestmode', cfg.channelEstMode = lower(char(val));
            case 'noiseestmode',   cfg.noiseEstMode   = lower(char(val));
            case 'strictsignal',   cfg.strictSignal   = logical(val);
            case 'wordlength',     wordLength         = double(val);
            case 'softbits',       softBits           = double(val);
            otherwise
                error('phy_config:UnknownOption', 'Unknown option: %s', key);
        end
    end

    % Fixed-point format derivation (unitary IFFT RMS ~ 0.90, channel peak gain +4.6 dB):
    %   QAM symbols in [-1.08, +1.08] -> 1 sign + 1 int bit  -> range [-2, +2), FL_sym  = WL - 2 (sfix16_En14)
    %   Unitary IFFT/ADC/FFT/EQ/LLRs  -> 1 sign + 3 int bits -> range [-8, +8), FL_data = WL - 4 (sfix16_En12)
    cfg.fxp.WL       = wordLength;
    cfg.fxp.FL_sym   = max(1, wordLength - 2);
    cfg.fxp.FL_data  = max(1, wordLength - 4);
    cfg.fxp.softBits = softBits;
    cfg.fxp.fm = fimath( ...
        'RoundingMethod', 'Nearest', ...
        'OverflowAction', 'Saturate', ...
        'ProductMode',    'FullPrecision', ...
        'SumMode',        'FullPrecision');
end

function m = buildModeStruct(row)
    m.rateMbps = row{1};
    m.rateBits = row{2}(:);
    m.modType  = row{3};
    m.codeRate = row{4};
    m.N_BPSC   = row{5};
    m.N_CBPS   = row{6};
    m.N_DBPS   = row{7};
    m.K_mod    = row{8};
    m.d_min    = row{9};
    m.d_free   = row{10};
    switch m.codeRate
        case '1/2', m.rateVal = 1/2; m.puncPat = [];
        case '2/3', m.rateVal = 2/3; m.puncPat = [1; 1; 1; 0];
        case '3/4', m.rateVal = 3/4; m.puncPat = [1; 1; 1; 0; 0; 1];
    end
end

function pre = buildPreambleTemplates(cfg)
    % Short Training Sequence S_{-26..26} (12 active tones spaced by 4 -> period 16)
    S_raw = [0, 0, 1+1j, 0, 0, 0, -1-1j, 0, 0, 0, 1+1j, 0, 0, 0, -1-1j, 0, 0, 0, ...
             -1-1j, 0, 0, 0, 1+1j, 0, 0, 0, 0, ...
             0, 0, 0, -1-1j, 0, 0, 0, -1-1j, 0, 0, 0, 1+1j, 0, 0, 0, 1+1j, 0, 0, 0, ...
             1+1j, 0, 0, 0, 1+1j, 0, 0].';
    S_seq = sqrt(13 / 6) * S_raw;

    % Long Training Sequence L_{-26..26} (52 BPSK active tones, DC = 0)
    L_seq = [1, 1, -1, -1, 1, 1, -1, 1, -1, 1, 1, 1, 1, 1, 1, -1, -1, 1, 1, -1, ...
             1, -1, 1, 1, 1, 1, 0, ...
             1, -1, -1, 1, 1, -1, 1, -1, 1, -1, -1, -1, -1, -1, 1, 1, -1, -1, 1, ...
             -1, 1, -1, 1, 1, 1, 1].';

    S_grid = zeros(cfg.N_FFT, 1);
    S_grid(cfg.activeBins) = S_seq;
    s_time = ifft(S_grid, cfg.N_FFT) * sqrt(cfg.N_FFT); % Unitary IFFT
    sts_cp = [s_time(33:64); s_time; s_time];           % 160 samples (10 x 16)

    L_grid = zeros(cfg.N_FFT, 1);
    L_grid(cfg.activeBins) = L_seq;
    l_time = ifft(L_grid, cfg.N_FFT) * sqrt(cfg.N_FFT); % Unitary IFFT
    lts_cp = [l_time(33:64); l_time; l_time];           % 160 samples (GI2=32 + 2x64)

    pre.S_seq      = S_seq;
    pre.L_seq      = L_seq;
    pre.S_grid     = S_grid;
    pre.L_grid     = L_grid;
    pre.s_time     = s_time;
    pre.l_time     = l_time;
    pre.sts_cp     = sts_cp;
    pre.lts_cp     = lts_cp;
    pre.fullPreamble = [sts_cp; lts_cp]; % 320 samples (16 us)
    pre.stsLen     = length(sts_cp);
    pre.ltsLen     = length(lts_cp);
    pre.totalLen   = length(pre.fullPreamble);
end
