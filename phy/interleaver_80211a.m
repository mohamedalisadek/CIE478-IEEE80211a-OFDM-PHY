function outVec = interleaver_80211a(inVec, N_CBPS, N_BPSC, action)
%INTERLEAVER_80211A Two-stage block interleaver/deinterleaver (IEEE 802.11a Sec. 17.3.5.6).
%   outVec = interleaver_80211a(inVec, N_CBPS, N_BPSC, 'interleave' | 'deinterleave')
%   Operates identically on binary bits (TX) and soft LLR metrics (RX).

    x = double(inVec(:));
    if mod(length(x), N_CBPS) ~= 0
        error('interleaver_80211a:LengthMismatch', ...
            'Input length (%d) must be a multiple of N_CBPS (%d).', length(x), N_CBPS);
    end

    s = max(N_BPSC / 2, 1);
    k = (0 : N_CBPS - 1).';
    i = (N_CBPS / 16) * mod(k, 16) + floor(k / 16);
    j = s * floor(i / s) + mod(i + N_CBPS - floor(16 * i / N_CBPS), s);
    perm = j + 1; % 1-based destination index for each input bit k

    inMat = reshape(x, N_CBPS, []);
    if strcmpi(action, 'interleave')
        outMat = zeros(size(inMat));
        outMat(perm, :) = inMat; % Scatter TX
    elseif strcmpi(action, 'deinterleave')
        outMat = inMat(perm, :); % Exact inverse gather RX
    else
        error('interleaver_80211a:BadAction', 'Action must be interleave or deinterleave.');
    end

    outVec = outMat(:);
end
