function out = qam_modem(inVec, modType, action)
%QAM_MODEM IEEE 802.11a Gray-coded symbol mapper and Max-Log soft LLR / hard demapper.
%   syms = qam_modem(bits, modType, 'map')
%   llrs = qam_modem(syms, modType, 'demap_soft')  % LLR > 0 -> bit 0, LLR < 0 -> bit 1
%   bits = qam_modem(syms, modType, 'demap_hard')
%   Supports: 'BPSK', 'QPSK', '16QAM', '64QAM' (IEEE 802.11a Sec. 17.3.5.7).

    modKey = upper(strrep(char(modType), '-', ''));
    switch modKey
        case 'BPSK'
            N_BPSC = 1; K_mod = 1;           pamLUT = [-1, 1];
        case 'QPSK'
            N_BPSC = 2; K_mod = 1/sqrt(2);   pamLUT = [-1, 1];
        case '16QAM'
            N_BPSC = 4; K_mod = 1/sqrt(10);  pamLUT = [-3, -1, 3, 1];
        case '64QAM'
            N_BPSC = 6; K_mod = 1/sqrt(42);  pamLUT = [-7, -5, -1, -3, 7, 5, 1, 3];
        otherwise
            error('qam_modem:UnsupportedMod', 'Unsupported modulation: %s', modType);
    end

    if strcmpi(action, 'map')
        bits = double(inVec(:));
        if mod(length(bits), N_BPSC) ~= 0
            error('qam_modem:BitLength', 'Bit count must be a multiple of N_BPSC=%d.', N_BPSC);
        end
        g = reshape(bits, N_BPSC, []).';
        if N_BPSC == 1
            out = pamLUT(g(:, 1) + 1).';
        else
            hb = N_BPSC / 2;
            w  = (2.^(hb - 1 : -1 : 0)).';
            I  = pamLUT(g(:, 1:hb) * w + 1).';
            Q  = pamLUT(g(:, hb+1:end) * w + 1).';
            out = K_mod * (I + 1j * Q);
        end
        return;
    end

    % Demapping: unscale received complex symbols to integer PAM grid
    rx = double(inVec(:));
    I_s = real(rx) / K_mod;
    Q_s = imag(rx) / K_mod;

    if N_BPSC == 1
        % BPSK: bit 0 -> -1, bit 1 -> +1 => (I-1)^2 - (I+1)^2 = -4*I (>0 for bit 0, <0 for bit 1)
        llr = -4 * I_s;
    else
        hb   = N_BPSC / 2;
        nSym = length(rx);
        llrI = zeros(nSym, hb);
        llrQ = zeros(nSym, hb);
        idxVals = 0 : (2^hb - 1);
        for b = 1:hb
            isOne = logical(bitget(idxVals, hb - b + 1));
            d1_I = min((I_s - pamLUT(isOne)).^2,  [], 2);
            d0_I = min((I_s - pamLUT(~isOne)).^2, [], 2);
            llrI(:, b) = (K_mod^2) * (d1_I - d0_I);

            d1_Q = min((Q_s - pamLUT(isOne)).^2,  [], 2);
            d0_Q = min((Q_s - pamLUT(~isOne)).^2, [], 2);
            llrQ(:, b) = (K_mod^2) * (d1_Q - d0_Q);
        end
        llr = reshape([llrI, llrQ].', [], 1);
    end

    if strcmpi(action, 'demap_soft')
        out = llr;
    elseif strcmpi(action, 'demap_hard')
        out = double(llr < 0);
    else
        error('qam_modem:BadAction', 'Action must be map, demap_soft, or demap_hard.');
    end
end
