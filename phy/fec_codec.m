function outVec = fec_codec(inVec, mode, cfg, action, softMode, opMode)
%FEC_CODEC IEEE 802.11a K=7 convolutional encoder/puncturer and Viterbi decoder.
%   codedBits   = fec_codec(inBits, mode, cfg, 'encode')
%   decodedBits = fec_codec(rxLLRs, mode, cfg, 'decode', 'unquant'|'soft'|'hard', 'term'|'trunc')
%   LLR sign convention matches MATLAB vitdec: LLR > 0 -> bit 0, LLR < 0 -> bit 1.

    if nargin < 5 || isempty(softMode)
        if strcmpi(cfg.precision, 'fixed')
            softMode = 'soft';
        else
            softMode = 'unquant';
        end
    end
    if nargin < 6 || isempty(opMode)
        opMode = 'term';
    end

    puncPat = mode.puncPat;

    if strcmpi(action, 'encode')
        bits = double(inVec(:));
        if isempty(puncPat)
            outVec = convenc(bits, cfg.trellis);
        else
            outVec = convenc(bits, cfg.trellis, puncPat);
        end
        return;
    end

    if ~strcmpi(action, 'decode')
        error('fec_codec:BadAction', 'Action must be encode or decode.');
    end

    metrics = double(inVec(:));
    % Estimate uncoded output length to clamp traceback safely (e.g., 24-bit SIGNAL)
    if isempty(puncPat)
        nOutEst = length(metrics) / 2;
    else
        nOutEst = length(metrics) * (length(puncPat) / sum(puncPat)) / 2;
    end
    tblen = min(cfg.viterbiTblen, floor(nOutEst));

    switch lower(softMode)
        case 'unquant'
            if isempty(puncPat)
                outVec = vitdec(metrics, cfg.trellis, tblen, opMode, 'unquant');
            else
                outVec = vitdec(metrics, cfg.trellis, tblen, opMode, 'unquant', puncPat);
            end

        case 'soft'
            nSoft   = cfg.fxp.softBits;
            maxCode = 2^nSoft - 1;
            % Adaptive dynamic clipping preserves full nSoft-bit resolution across SNRs
            clipLim = max(2.5 * mean(abs(metrics)), 1e-6);
            normVal = max(-clipLim, min(clipLim, metrics)) / clipLim; % +1 -> bit 0, -1 -> bit 1
            % MATLAB vitdec 'soft': 0 = strongest bit 0, (2^nSoft - 1) = strongest bit 1
            qMetrics = max(0, min(maxCode, round((1 - normVal) * 0.5 * maxCode)));
            if isempty(puncPat)
                outVec = vitdec(qMetrics, cfg.trellis, tblen, opMode, 'soft', nSoft);
            else
                outVec = vitdec(qMetrics, cfg.trellis, tblen, opMode, 'soft', nSoft, puncPat);
            end

        case 'hard'
            hardBits = double(metrics < 0);
            if isempty(puncPat)
                outVec = vitdec(hardBits, cfg.trellis, tblen, opMode, 'hard');
            else
                outVec = vitdec(hardBits, cfg.trellis, tblen, opMode, 'hard', puncPat);
            end

        otherwise
            error('fec_codec:BadSoftMode', 'Unsupported softMode: %s', softMode);
    end

    outVec = double(outVec(:));
end
