# RU-EN Vocab Card

A Plasma 6 desktop widget for practicing English–Russian vocabulary.

## Features

- Built-in offline vocabulary with 2,924 English headwords and Russian translations.
- Randomized review cycles without repeating a card before the current cycle ends.
- Progress tracking, learned/hidden word states, and a dictionary editor for custom entries.
- Local persistence through Plasma applet configuration.
- Optional donation panel with offline QR images for BTC, ETH, SOL and TON.

## Compatibility

- KDE Plasma 6.0 or newer.
- Qt 6.6 or newer (the minimum Qt version supported by Plasma 6.0).

## Install

Build the package from the project directory with `./scripts/package.sh`. Download the generated `dist/ru-en-vocab-card-1.18.plasmoid` or use it directly:

```sh
kpackagetool6 --type Plasma/Applet --install dist/ru-en-vocab-card-1.18.plasmoid
```

To update an existing installation:

```sh
kpackagetool6 --type Plasma/Applet --upgrade dist/ru-en-vocab-card-1.18.plasmoid
```

After installation, add **RU-EN Vocab Card** from Plasma's widget browser.

## Test from source

From the project directory:

```sh
plasmoidviewer -a . --location=floating --formfactor=planar
```

For an installed widget, an alternative is:

```sh
plasmawindowed ru-en-vocab-card
```

## License

GPL-3.0-only. See [LICENSE](LICENSE).
