<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/player-still.png">
    <img src="docs/images/player.png" width="836" alt="Onda playing a video of Chel, the Seafoam Labs mascot, surfing a big wave, with the playlist open beside it. The played part of the seekbar ripples like a wave.">
  </picture>
</p>

<h1 align="center">Onda</h1>

<p align="center">The video player for <a href="https://github.com/Seafoam-Labs/pearl">Pearl</a>, where the seekbar is a wave.</p>

<p align="center">
  <a href="#installing">Install</a> ·
  <a href="https://github.com/Seafoam-Labs/onda/releases">Releases</a> ·
  <a href="https://github.com/Seafoam-Labs/onda/issues">Report a bug</a>
</p>

## About

Onda is Portuguese for *wave*. The seekbar ripples while something plays and goes flat when you pause.

[mpv](https://mpv.io) does the playing, so Onda opens the same files and answers to the same keys.

## Features

- A playlist you can drop files into and reorder by dragging
- Menus for audio tracks and subtitles
- Settings for picture, sound and subtitles, no config file needed
- Colors from Pearl or your GTK theme, or plain light and dark
- See-through controls, if you want more of the video
- Shows up in your desktop's media controls
- In English and Brazilian Portuguese, and you can [add your language](po/README.md)
- Your own `mpv.conf`, `input.conf` and scripts in `~/.config/onda/mpv`, apart from your regular mpv setup

## Installing

On [Devario](https://github.com/Seafoam-Labs/devario-os):

```sh
sudo shelly install standard onda
```

On other distros, build it from source. You need [Zig](https://ziglang.org/download/) 0.17.1 and the development packages for GTK 4, mpv 0.42 or newer, libepoxy, libpng, libarchive and curl.

```sh
git clone https://github.com/Seafoam-Labs/libpearl
git clone https://github.com/Seafoam-Labs/onda
cd onda
zig build -Dsystem-core=false -Doptimize=safe --prefix ~/.local
```

That installs Onda with its icon and menu entry under `~/.local`, so make sure `~/.local/bin` is in your `PATH`.

## License

[GPL-3.0-only](LICENSE)
