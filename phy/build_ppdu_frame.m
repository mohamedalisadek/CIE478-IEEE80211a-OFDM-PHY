function frame = build_ppdu_frame(payloadBytes, cfg)
%BUILD_PPDU_FRAME Encapsulate a <=1000-byte payload into an IEEE 802.11a PPDU frame.
%   frame = build_ppdu_frame(payloadBytes, cfg)
%   Performs:
%     1. Byte -> 8-bit binary conversion (LSB-first per IEEE 802.11a Sec. 17.3.5.2)
%     2. 24-bit SIGNAL header construction: RATE(4) + R(1) + LENGTH(12) + PARITY(1) + TAIL(6)
%     3. DATA field symbol sizing: N_sym = ceil((8*L + 6) / N_DBPS), appending 6 tail + N_pad zeros
%     4. Attaching standard Preamble metadata (STS 160 samp + LTS 160 samp)

    bytesCol = uint8(payloadBytes(:));
    numBytes = length(bytesCol);
    if numBytes < 1 || numBytes > 4095
        error('build_ppdu_frame:InvalidLength', ...
            'Payload byte length (%d) must be in 1..4095.', numBytes);
    end

    % 1. Byte -> Binary (LSB-first per byte, matching IEEE 802.11a bit order)
    bitMat      = mod(floor(double(bytesCol) ./ (2.^(0:7))), 2); % [numBytes x 8]
    payloadBits = reshape(bitMat.', [], 1);                      % [8*numBytes x 1]
    numBits     = length(payloadBits);

    % 2. 24-bit SIGNAL Header (always BPSK, r=1/2, unscrambled)
    %    Bits 0..3: RATE | Bit 4: Reserved(0) | Bits 5..16: LENGTH (LSB-first)
    %    Bit 17: Even Parity over bits 0..16  | Bits 18..23: 6 Tail zeros
    lenBits    = mod(floor(numBytes ./ (2.^(0:11))), 2).';
    sig17      = [cfg.mode.rateBits(:); 0; lenBits];
    parityBit  = mod(sum(sig17), 2);
    signalBits = [sig17; parityBit; zeros(cfg.tailBits, 1)]; % 24 bits

    % 3. DATA Field Sizing (integer number of OFDM symbols)
    N_DBPS        = cfg.mode.N_DBPS;
    N_sym         = ceil((numBits + cfg.tailBits) / N_DBPS);
    N_pad         = N_sym * N_DBPS - (numBits + cfg.tailBits);
    dataFieldBits = [payloadBits; zeros(cfg.tailBits, 1); zeros(N_pad, 1)];

    frame = struct( ...
        'mode',          cfg.mode, ...
        'numBytes',      numBytes, ...
        'numBits',       numBits, ...
        'payloadBytes',  bytesCol, ...
        'payloadBits',   payloadBits, ...
        'signalBits',    signalBits, ...
        'N_sym',         N_sym, ...
        'N_pad',         N_pad, ...
        'dataFieldBits', dataFieldBits, ...
        'preamble',      cfg.preamble);
end
