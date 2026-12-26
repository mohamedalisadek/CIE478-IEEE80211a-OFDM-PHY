function outBits = scrambler_80211a(inBits, seed)
%SCRAMBLER_80211A Frame-synchronous length-127 LFSR scrambler/descrambler.
%   Implements IEEE 802.11a Sec. 17.3.5.4 generator S(x) = x^7 + x^4 + 1.
%   Because XOR is self-inverse, identical calls scramble (TX) & descramble (RX).

    if nargin < 2 || isempty(seed)
        seed = [1 0 1 1 1 0 1];
    end

    bits = double(inBits(:)) ~= 0;
    n    = length(bits);
    reg  = double(seed(:).') ~= 0;

    prbs = false(n, 1);
    for k = 1:n
        fb      = xor(reg(7), reg(4));
        prbs(k) = fb;
        reg     = [fb, reg(1:6)];
    end

    outBits = double(xor(bits, prbs));
end
