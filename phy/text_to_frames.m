function [frames, rawBytes, info] = text_to_frames(source, cfg, maxSegments)
%TEXT_TO_FRAMES Convert an ASCII text file or byte array into 1000-B 802.11a PPDU frames.
%   [frames, rawBytes, info] = text_to_frames(filePathOrBytes, cfg, maxSegments)
%   - If source is a char/string path to an existing file, reads raw ASCII bytes.
%   - If source is a uint8/numeric byte vector, segments it directly (e.g., random payload).
%   - Optional maxSegments limits how many 1000-byte frames are returned (for fast BER sweeps).

    if ischar(source) || isstring(source)
        fid = fopen(char(source), 'rb');
        if fid == -1
            error('text_to_frames:FileNotFound', 'Cannot open file: %s', char(source));
        end
        rawBytes = uint8(fread(fid, '*uint8'));
        fclose(fid);
        sourceName = char(source);
    else
        rawBytes = uint8(source(:));
        sourceName = 'byte_array';
    end

    segSize   = cfg.segBytes;
    totalB    = length(rawBytes);
    nSegTotal = ceil(totalB / segSize);
    if nargin >= 3 && ~isempty(maxSegments) && isfinite(maxSegments)
        nSeg = min(nSegTotal, maxSegments);
    else
        nSeg = nSegTotal;
    end

    frames = repmat(build_ppdu_frame(rawBytes(1:min(segSize, totalB)), cfg), nSeg, 1);
    for s = 2:nSeg
        iStart = (s - 1) * segSize + 1;
        iEnd   = min(s * segSize, totalB);
        frames(s) = build_ppdu_frame(rawBytes(iStart:iEnd), cfg);
    end

    % Compute bit-level payload statistics (useful for Random vs. ASCII Text analysis)
    allBits = vertcat(frames.payloadBits);
    bitMat  = reshape(allBits, 8, []).'; % columns 1..8 = bit0(LSB)..bit7(MSB)
    info = struct( ...
        'sourceName',  sourceName, ...
        'totalBytes',  totalB, ...
        'usedBytes',   sum([frames.numBytes]), ...
        'numSegments', nSeg, ...
        'totalSegs',   nSegTotal, ...
        'probOneAll',  mean(allBits), ...
        'probOneByBit', mean(bitMat, 1));
end
