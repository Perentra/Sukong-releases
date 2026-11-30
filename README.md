# Sukong releases

Installers and the update feed of Sukong. Download the newest version from
[Releases](https://github.com/Perentra/Sukong-releases/releases/latest):

- Windows: `sukong-gui_<version>_x64-setup.exe`
- macOS (Apple silicon): `Sukong_<version>_aarch64.dmg`

Sukong checks `latest.json` here when it starts and offers the update in
Settings › Updates. Every installer is signed with Sukong's release key, and
the app runs only an installer whose signature matches.

This repository holds no source code: its workflow builds the private source
and publishes the files here.
