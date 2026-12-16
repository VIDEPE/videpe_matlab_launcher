# Contributor Guide

Thank you for your interest in improving this project.
This project is open-source under the AGPL-3.0-only and
welcomes contributions in the form of bug reports, feature requests, and pull requests.

Here is a list of important resources for contributors:

- [Source Code]
- [Issue Tracker]

## How to report a bug

Report bugs on the [Issue Tracker].

When filing an issue, make sure to answer these questions:

- Which operating system and MATLAB version are you using?
- Which version of this project are you using?
- What did you do?
- What did you expect to see?
- What did you see instead?

The best way to get your bug fixed is to provide a test case,
and/or steps to reproduce the issue.

## How to request a feature

Request features on the [Issue Tracker].

## How to set up your development environment

You need MATLAB R2018b or later. No additional MATLAB toolbox or package manager is required.

Clone the repository and open its root folder in MATLAB, or add that folder to the MATLAB path:

```matlab
addpath(fullfile('path', 'to', 'videpe_matlab_launcher'))
```

Run the launcher from MATLAB:

```matlab
videpe_matlab_launcher
```

## How to test the project

There is no automated test suite yet. To smoke-test a change, obtain a VIDEPE build as described in the README, then run `videpe_matlab_launcher` in MATLAB and confirm that the selected files open in the browser. Also test passing file paths directly to the function when changing its input handling.

## How to submit changes

Open a [pull request] to submit changes to this project.

Your pull request needs to meet the following guidelines for acceptance:

- Include focused tests or reproducible manual test steps when changing behavior.
- If your changes add functionality, update the README accordingly.

Feel free to submit early, though—we can always iterate on this.

It is recommended to open an issue before starting work on anything.
This will allow a chance to talk it over with the owners and validate your approach.

[source code]: https://github.com/VIDEPE/videpe_matlab_launcher
[issue tracker]: https://github.com/VIDEPE/videpe_matlab_launcher/issues
[pull request]: https://github.com/VIDEPE/videpe_matlab_launcher/pulls
