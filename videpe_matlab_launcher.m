function videpe_matlab_launcher(files, videpeDir)
%VIDEPE_MATLAB_LAUNCHER Open selected data files in a local VIDEPE instance.
%   VIDEPE_MATLAB_LAUNCHER() opens a file picker.
%   VIDEPE_MATLAB_LAUNCHER(FILES) opens the paths in FILES, a character vector
%   or cell array of character vectors.
%   VIDEPE_MATLAB_LAUNCHER(FILES, VIDEPEDIR) uses a custom VIDEPE build folder.
%
%   The default build folder is videpe-dist at the repository root. Press
%   Ctrl+C in MATLAB to stop the local server.

    launcherDir = fileparts(mfilename('fullpath'));
    if nargin < 2 || isempty(videpeDir)
        videpeDir = fullfile(launcherDir, 'videpe-dist');
    end
    videpeDir = char(videpeDir);
    if exist(fullfile(videpeDir, 'index.html'), 'file') ~= 2
        error('VIDEPE:BuildNotFound', ...
            'VIDEPE build not found at "%s". See README.md for setup.', videpeDir);
    end

    if nargin < 1 || isempty(files)
        [selected, directory] = uigetfile({'*.*', 'All files'}, ...
            'Select files to open in VIDEPE (Ctrl/Shift-click to select more)', ...
            'MultiSelect', 'on');
        if isequal(selected, 0)
            fprintf('No files selected; VIDEPE was not started.\n');
            return;
        end
        if ischar(selected)
            selected = {selected};
        end
        files = cellfun(@(name) fullfile(directory, name), selected, ...
            'UniformOutput', false);
    elseif ischar(files)
        files = {files};
    elseif isstring(files)
        files = cellstr(files);
    end

    if ~iscell(files) || ~all(cellfun(@ischar, files))
        error('VIDEPE:InvalidFiles', ...
            'FILES must be a character vector, string array, or cell array of character vectors.');
    end
    files = cellfun(@(path) char(path), files, 'UniformOutput', false);
    for k = 1:numel(files)
        if exist(files{k}, 'file') ~= 2
            error('VIDEPE:FileNotFound', 'Selected file not found: "%s".', files{k});
        end
    end

    root = char(java.io.File(videpeDir).getCanonicalPath());
    token = strrep(char(java.util.UUID.randomUUID().toString()), '-', '');
    server = java.net.ServerSocket(0, 50, java.net.InetAddress.getByName('127.0.0.1'));
    serverCleanup = onCleanup(@() closeJavaObject(server));
    server.setSoTimeout(1000);
    port = server.getLocalPort();

    launchUrl = sprintf('http://127.0.0.1:%d/videpe/?token=%s', port, token);
    web(launchUrl, '-browser');
    fprintf('VIDEPE is running at %s\n', launchUrl);
    fprintf('Stop the local server with Ctrl+C in MATLAB''s Command Window.\n');

    while true
        try
            client = server.accept();
        catch exception
            if isSocketTimeout(exception)
                drawnow;
                continue;
            end
            rethrow(exception);
        end
        try
            handleClient(client, root, files, token);
        catch exception
            if isClientSocketError(exception)
                continue;
            end
            rethrow(exception);
        end
    end
end

function handleClient(client, root, files, token)
    clientCleanup = onCleanup(@() closeJavaObject(client));
    client.setSoTimeout(10000);
    reader = java.io.BufferedReader( ...
        java.io.InputStreamReader(client.getInputStream(), 'UTF-8'));
    try
        requestLine = char(reader.readLine());
        if isempty(requestLine)
            return;
        end

        requestParts = regexp(requestLine, '\s+', 'split');
        if numel(requestParts) ~= 3 || ~strcmp(requestParts{1}, 'GET')
            sendResponse(client.getOutputStream(), 405, 'text/plain', ...
                uint8('Only GET requests are supported.'));
            return;
        end

        requestUri = java.net.URI(requestParts{2});
        path = char(requestUri.getPath());
        authorization = '';
        headerCount = 0;
        headerLine = char(reader.readLine());
        while ~isempty(headerLine)
            headerCount = headerCount + 1;
            if headerCount > 100
                sendResponse(client.getOutputStream(), 431, 'text/plain', ...
                    uint8('Too many request headers.'));
                return;
            end
            if strncmpi(headerLine, 'Authorization:', 14)
                authorization = strtrim(headerLine(15:end));
            end
            headerLine = char(reader.readLine());
        end
    catch exception
        if isSocketTimeout(exception)
            return;
        end
        if strcmp(exception.identifier, 'MATLAB:Java:GenericException') && ...
                contains(exception.message, 'URISyntaxException')
            sendResponse(client.getOutputStream(), 400, 'text/plain', ...
                uint8('Invalid request path.'));
            return;
        end
        rethrow(exception);
    end

    output = client.getOutputStream();
    if strncmp(path, '/api/', 5)
        if ~strcmp(authorization, ['Bearer ' token])
            sendResponse(output, 401, 'text/plain', uint8('Unauthorized.'), ...
                'WWW-Authenticate: Bearer');
            return;
        end

        if strcmp(path, '/api/session')
            entries = cell(1, numel(files));
            for k = 1:numel(files)
                [~, name, extension] = fileparts(files{k});
                entries{k} = struct('name', [name extension], ...
                    'url', sprintf('/api/files/%d', k - 1));
            end
            session.version = 1;
            session.title = 'Example launch';
            session.files = entries;
            sendResponse(output, 200, 'application/json', ...
                uint8(unicode2native(jsonencode(session), 'UTF-8')));
            return;
        end

        fileMatch = regexp(path, '^/api/files/([0-9]+)$', 'tokens', 'once');
        if ~isempty(fileMatch)
            index = str2double(fileMatch{1}) + 1;
            if index >= 1 && index <= numel(files)
                sendFile(output, files{index}, 'application/octet-stream');
                return;
            end
        end
        sendResponse(output, 404, 'text/plain', uint8('Not found.'));
        return;
    end

    if strcmp(path, '/videpe/app-config.js')
        config = ['window.videpeConfig = ' ...
            jsonencode(struct('hostApp', struct('name', 'MATLAB', 'apiBase', '/api'))) ';'];
        sendResponse(output, 200, 'text/javascript', ...
            uint8(unicode2native(config, 'UTF-8')));
        return;
    end

    if strncmp(path, '/videpe/', 8)
        relativePath = path(9:end);
        if isempty(relativePath)
            relativePath = 'index.html';
        end
        relativePath = strrep(relativePath, '/', filesep);
        requestedFile = java.io.File(root, relativePath);
        canonicalFile = char(requestedFile.getCanonicalPath());
        rootPrefix = [root filesep];
        if strncmp(canonicalFile, rootPrefix, length(rootPrefix)) && ...
                exist(canonicalFile, 'file') == 2
            sendFile(output, canonicalFile, contentType(canonicalFile));
            return;
        end
    end

    sendResponse(output, 404, 'text/plain', uint8('Not found.'));
end

function timedOut = isSocketTimeout(exception)
    timedOut = strcmp(exception.identifier, 'MATLAB:Java:GenericException') && ...
        contains(exception.message, 'SocketTimeoutException');
end

function socketError = isClientSocketError(exception)
    socketError = strcmp(exception.identifier, 'MATLAB:Java:GenericException') && ...
        (contains(exception.message, 'SocketException') || ...
        contains(exception.message, 'SocketTimeoutException'));
end

function sendFile(output, path, mimeType)
    details = dir(path);
    fileId = fopen(path, 'rb');
    if fileId < 0
        sendResponse(output, 404, 'text/plain', uint8('File not found.'));
        return;
    end
    fileCleanup = onCleanup(@() fclose(fileId));
    writeHeaders(output, 200, mimeType, details.bytes);
    while true
        bytes = fread(fileId, 1024 * 1024, '*uint8');
        if isempty(bytes)
            break;
        end
        output.write(typecast(bytes(:), 'int8'), 0, numel(bytes));
    end
    output.flush();
end

function sendResponse(output, status, mimeType, body, extraHeader)
    if nargin < 5
        extraHeader = '';
    end
    body = uint8(body(:));
    writeHeaders(output, status, mimeType, numel(body), extraHeader);
    if ~isempty(body)
        output.write(typecast(body, 'int8'), 0, numel(body));
    end
    output.flush();
end

function writeHeaders(output, status, mimeType, bodyLength, extraHeader)
    if nargin < 5
        extraHeader = '';
    end
    reason = statusReason(status);
    headers = sprintf(['HTTP/1.1 %d %s\r\n' ...
        'Content-Type: %s\r\n' ...
        'Content-Length: %d\r\n' ...
        'Connection: close\r\n%s\r\n'], ...
        status, reason, mimeType, bodyLength, headerLine(extraHeader));
    headerBytes = unicode2native(headers, 'UTF-8');
    output.write(typecast(headerBytes(:), 'int8'), 0, numel(headerBytes));
    output.flush();
end

function value = headerLine(header)
    if isempty(header)
        value = '';
    else
        value = sprintf('%s\r\n', header);
    end
end

function reason = statusReason(status)
    switch status
        case 200
            reason = 'OK';
        case 400
            reason = 'Bad Request';
        case 401
            reason = 'Unauthorized';
        case 404
            reason = 'Not Found';
        case 405
            reason = 'Method Not Allowed';
        case 431
            reason = 'Request Header Fields Too Large';
        otherwise
            error('VIDEPE:InvalidStatus', 'Unsupported HTTP status code: %d.', status);
    end
end

function mimeType = contentType(path)
    [~, ~, extension] = fileparts(path);
    switch lower(extension)
        case '.html'
            mimeType = 'text/html';
        case '.js'
            mimeType = 'text/javascript';
        case '.css'
            mimeType = 'text/css';
        case '.json'
            mimeType = 'application/json';
        case '.svg'
            mimeType = 'image/svg+xml';
        case '.png'
            mimeType = 'image/png';
        case {'.jpg', '.jpeg'}
            mimeType = 'image/jpeg';
        case '.gif'
            mimeType = 'image/gif';
        case '.ico'
            mimeType = 'image/x-icon';
        case '.wasm'
            mimeType = 'application/wasm';
        case '.woff'
            mimeType = 'font/woff';
        case '.woff2'
            mimeType = 'font/woff2';
        case '.ttf'
            mimeType = 'font/ttf';
        case '.xml'
            mimeType = 'application/xml';
        case '.txt'
            mimeType = 'text/plain';
        otherwise
            mimeType = 'application/octet-stream';
    end
end

function closeJavaObject(object)
    object.close();
end
