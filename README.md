# Aeneid

Aeneid is a Windows self-discipline video player. The single `setup.bat` downloader fetches the player and the video from a public GitHub repository, adds Aeneid to the current Windows user's Startup folder, then starts playback immediately.

## Repository layout

Keep this folder structure in the repository:

```text
Aeneid/
├── setup.bat
├── resume.bat
├── aeneid.ps1
├── savedata.json
└── sources/
    └── your-video-name.mp4
```

Put exactly one supported video in `sources/`. It can have any filename; supported extensions are `.mp4`, `.webm`, and `.ogv`. These are formats supported by the Edge HTML video player. To change the video delivered to new users, replace the video in this folder in the repo. Keep only one supported video there so the downloader and player can choose it unambiguously.

## Set up the GitHub repo

1. Create a **public** GitHub repository. The setup script uses GitHub's unauthenticated contents API, so a private repository would need a different authentication approach.
2. Upload the contents of this `Aeneid/` folder to an `Aeneid/` directory at the repository root, including the one video under `Aeneid/sources/`.
3. Edit the first settings in `setup.bat`: set `GITHUB_OWNER`, `GITHUB_REPO`, and `GITHUB_BRANCH` to your account or organization, repository, and branch.
4. Save and upload the edited `setup.bat`. Users download that one file from GitHub and run it on Windows 10/11 with Microsoft Edge installed.

The script downloads `resume.bat`, `aeneid.ps1`, and `savedata.json` from the configured raw GitHub folder. It asks the GitHub API for the contents of `Aeneid/sources/`, requires exactly one supported video, and downloads that file using its existing name. The current project's video is an H.264/AAC MP4 named `videoplayback.mp4`; renaming or replacing it in the repo is supported.

## Playback and cleanup

- `setup.bat` downloads the files to `%LOCALAPPDATA%\Aeneid`, copies `resume.bat` to the current user's Startup folder, and launches it immediately.
- `aeneid.ps1` locates the only supported video in `sources/`, resumes its saved timestamp, and launches it fullscreen in Edge kiosk mode.
- Progress is saved every 10 seconds. Press `Ctrl+Shift+A` to stop early.
- On completion, shortcut exit, or normal Edge closure, Aeneid removes its own Startup entry, temporary player and isolated Edge profile, and downloaded install folder. Cleanup is limited to Aeneid-created files; it does not clear general browser history, Windows logs, or unrelated user files.

This project can be edited on macOS, but Windows behavior needs to be checked on a Windows machine.
