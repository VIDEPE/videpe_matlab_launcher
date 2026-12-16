# VIDEPE MATLAB launcher

A minimal MATLAB function for launching [VIDEPE](https://videpe.github.io/videpe/) as a neural data file viewer from the MATLAB workspace or an app.

This launcher is for a local computer with MATLAB installed. It supports MATLAB
R2018b and later and uses MATLAB's bundled Java runtime; it does not require an external server.

## Run from MATLAB

Change MATLAB's current folder to the repository root, then run:

```matlab
videpe_matlab_launcher
```

If the repository is not MATLAB's current folder, add its location to the MATLAB path first:

```matlab
addpath(fullfile('path', 'to', 'videpe_matlab_launcher'))
videpe_matlab_launcher
```

Select one or more files in the dialog. VIDEPE opens in the default browser
with the files loaded. Press Ctrl+C in MATLAB to stop the local server. The
listener checks for the interrupt at least once per second and closes its
local port when it exits.

You can also pass paths directly, which is useful when calling the launcher
from an analysis script:

```matlab
files = {
    fullfile('videpe-dist', 'demo_data', 'anat', 'sub-synth_T1w.nii.gz'), ...
    fullfile('videpe-dist', 'demo_data', 'eeg', 'sub-synth_task-rest_desc-spkavgall_eeg.vhdr'), ...
    fullfile('videpe-dist', 'demo_data', 'eeg', 'sub-synth_task-rest_desc-spkavgall_eeg.eeg'), ...
    fullfile('videpe-dist', 'demo_data', 'eeg', 'sub-synth_electrodes.tsv'), ...
    fullfile('videpe-dist', 'demo_data', 'eeg', 'sub-synth_desc-eloreta_inversefilters.mat')
};
videpe_matlab_launcher(files)
```

Or specify a VIDEPE build in a different folder:

```matlab
videpe_matlab_launcher({fullfile('data', 'recording.edf')}, ...
    fullfile('apps', 'videpe-dist'))
```

## What is this for?

This repository is a working reference for running VIDEPE in **host-app mode** from MATLAB. The launcher serves VIDEPE locally and tells it which files to open, allowing MATLAB workflows and apps to use VIDEPE as their viewer. Users see their data straight away, without locating and dragging in files themselves, and everything stays on their own computer. It follows VIDEPE's [host app integration guide](https://github.com/VIDEPE/videpe/blob/main/docs/host-app-integration.md).

[VIDEPE](https://videpe.github.io/videpe/) (*Visualization & Integration of Data for Epilepsy Presurgical Evaluation*) is a web-based viewer for EEG and neuroimaging data (EEG, electrode positions, MRI, PET, SPECT and meshes), developed at the Epilepsy and Brain Networks Lab at UNIGE. All processing happens in the browser and files are never uploaded. VIDEPE is for research use only; it is not a medical device.

- **VIDEPE on GitHub**: [github.com/VIDEPE/videpe](https://github.com/VIDEPE/videpe)
- **Try VIDEPE online**: [videpe.github.io/videpe](https://videpe.github.io/videpe/)

The MATLAB function ([videpe_matlab_launcher.m](videpe_matlab_launcher.m)):

1. Lets you select files in MATLAB's file picker or pass file paths as a function argument.
2. Starts a local HTTP server bound to `127.0.0.1` on a free port.
3. Serves the VIDEPE build under `/videpe/`, replacing its `app-config.js` to switch on host-app mode.
4. Exposes a small API under `/api/` (`/api/session` lists the files, `/api/files/<n>` serves their contents). Every API request must carry a random token that is generated fresh for each launch.
5. Opens VIDEPE in your default browser, which loads the session and shows the files.

The function uses MATLAB's built-in file picker and browser integration, plus MATLAB's bundled Java runtime for the local HTTP server. No separate server or MATLAB toolbox is required.

## Quick Start

### 1. Get the VIDEPE build

VIDEPE is published as a Docker image (`ghcr.io/videpe/videpe`). You only need Docker to copy the built files out of it; the image is never run as a server. From the repo root:

```bash
docker create --pull always --platform linux/amd64 --name videpe ghcr.io/videpe/videpe:latest
docker cp videpe:/usr/share/nginx/html/videpe ./videpe-dist
docker rm videpe
```

- `docker create` downloads the image and prepares a container without starting it.
- `docker cp` copies the built site into `./videpe-dist`, where the launcher expects it.
- `docker rm` removes the temporary container.
- `--platform linux/amd64` is required on ARM machines (such as Apple Silicon Macs), as the image is only published for amd64. The extracted files work on any platform.
- Host-app mode needs VIDEPE **0.22.0 or later**. To pin a version, replace `latest` with a version number, for example `ghcr.io/videpe/videpe:0.22.0`.

Re-run these commands to update to a newer VIDEPE release. The `videpe-dist/` folder is by default ignored by git.

### 2. Run the launcher

Run it from the repository root. By default, the launcher looks for `videpe-dist` next to the MATLAB function:

```matlab
videpe_matlab_launcher
```

Choose files in the dialog, or pass their paths directly as shown above. VIDEPE opens in your browser with the selected files loaded. Stop the server with `Ctrl+C` in MATLAB's Command Window.

### Troubleshooting

- **404 on `/videpe/`**: `videpe-dist` was not found. Check that you extracted the build and are running from the repo root.
- **VIDEPE shows its normal start screen instead of loading your files**: VIDEPE did not switch to host-app mode, so it started as the standalone app, where you add files yourself. This happens when the `hostApp` config in `app-config.js` is missing or invalid, or when the VIDEPE build is older than 0.22.0. Check the browser console for a warning and check your VIDEPE version.
- **The file picker does not appear**: pass the file paths directly to `videpe_matlab_launcher(files)`.
- **VIDEPE says the session version is not supported**: the `version` in the session does not match a host-app contract version this VIDEPE build supports. See [The session format](#the-session-format).

## The session format

The session is the heart of the integration: it is how your app tells VIDEPE what to open. VIDEPE fetches it once at startup with `GET /api/session` (more precisely `{apiBase}/session`), sending the header `Authorization: Bearer <token>`. Your app answers with JSON like this:

```json
{
  "version": 1,
  "title": "Patient 012 – resting state",
  "files": [
    { "name": "rec.vhdr", "url": "/api/files/0" },
    { "name": "rec.eeg", "url": "/api/files/1" },
    { "name": "sub-012_T1w.nii.gz", "url": "/api/files/2" }
  ]
}
```

| Field | Required | Meaning |
|---|---|---|
| `version` | yes | The version of the **host-app contract** your app follows, as a number. See below. |
| `title` | no | Shown next to the app name. An empty or non-string value is ignored. |
| `files` | yes | The files to open. May be empty, in which case VIDEPE tells the user there was nothing to open. |
| `files[].name` | yes | The file name, with its extension. VIDEPE picks the viewer from the extension, so it must be the real one (for example `.vhdr`, `.edf`, `.nii.gz`). Files of unsupported types are skipped, without being downloaded, and the user is warned. |
| `files[].url` | yes | A path on the same server, starting with `/`. VIDEPE downloads it with `GET` and the same `Authorization` header, so it must never point to another server. |

If the JSON is invalid or any file entry breaks these rules, VIDEPE rejects the whole session before downloading anything.

### Use the correct `version`

`version` is **not** the VIDEPE version. It is the version of the contract between VIDEPE and host apps: the shape of the session and the rules above. VIDEPE accepts only the contract versions it supports, and rejects any other with a message asking the user to update VIDEPE or the host app.

- The current contract version is **`1`**, supported from VIDEPE 0.22.0 on.
- The launcher sets it in `session.version` in [videpe_matlab_launcher.m](videpe_matlab_launcher.m).
- Only change it when the [host app integration guide](https://github.com/VIDEPE/videpe/blob/main/docs/host-app-integration.md) introduces a new contract version, and update the session to match. A new contract may change fields, so bumping the number alone is not enough.

### How the launcher builds it

The launcher lists the selected files in order: the first one gets `/api/files/0`, the next `/api/files/1`, and so on. `name` is the file's own name, so the extension is preserved, and the real file paths on your computer never reach the browser. Files that belong together, such as BrainVision's `.vhdr` + `.eeg`, must all be selected and share the same base name.

## Notes

- The launcher binds its HTTP server to `127.0.0.1` on an automatically chosen
  port. It is not exposed to other computers on the network.
- VIDEPE and selected files are served locally. The API requires a fresh,
  random bearer token for each launcher run.
- Files are streamed in chunks rather than loaded all at once.
- A file that belongs with another file (for example, BrainVision `.vhdr` and
  `.eeg`) must be selected together. VIDEPE uses each filename extension to
  choose its viewer.
- The launcher implements the VIDEPE host-app contract and needs
  VIDEPE 0.22.0 or later.
- Some browser requests may be handled sequentially because the lightweight
  server accepts one connection at a time. This is suitable for the local
  single-user launcher; if you need concurrent clients, use a dedicated
  production web server instead.

## References

- [VIDEPE](https://github.com/VIDEPE/videpe) - Visualization & Integration of Data for Epilepsy Presurgical Evaluation, the viewer this launcher hosts. Try it online at [videpe.github.io/videpe](https://videpe.github.io/videpe/). If you use it in your work, please cite it: [doi:10.5281/zenodo.23312820](https://doi.org/10.5281/zenodo.23312820).
- [VIDEPE host app integration guide](https://github.com/VIDEPE/videpe/blob/main/docs/host-app-integration.md) - The contract this launcher implements.

## License

Copyright (C) 2026 Nicolas Roehri

Licensed under the [GNU Affero General Public License v3.0 only](LICENSE) (`AGPL-3.0-only`), the same license as [VIDEPE](https://github.com/VIDEPE/videpe).

## Contact

Created by [Nicolas Roehri](https://github.com/Roehrin)
