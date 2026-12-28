# Onda

Onda is the first-party video player for Pearl. It embeds libmpv in-process and presents a libpearl (GTK4) interface.

## Status

Implementation in progress. See [`docs/PROGRESS.md`](docs/PROGRESS.md) for
completed batches and verification evidence.

Build contract: [`docs/IMPLEMENTATION_PLAN.md`](docs/IMPLEMENTATION_PLAN.md). 

Builds require a sibling `libpearl` directory or symlink pointing at the
installed libpearl source tree (default `/usr/share/zig/libpearl`), providing
both `../libpearl` and `../libpearl/i18n`. `zig build` links the installed
`libpearl-1` shared core by default; pass `-Dsystem-core=false` to build the
libpearl core in-tree.

Devario packaging follows libpearl's stable/nightly variants:
[`packaging/Devario/onda-nightly/PKGBUILD`](packaging/Devario/onda-nightly/PKGBUILD)
builds the rolling `v<version>-nightly` prerelease tag, and
[`packaging/Devario/onda/PKGBUILD`](packaging/Devario/onda/PKGBUILD) builds the
immutable `v<version>` release archive. There is no `-git` recipe; the
corresponding tags must exist before either package can fetch its source.
`zig build install --prefix <prefix>` also installs the desktop entry, icon and
metainfo alongside the executable.

Localization uses gettext PO catalogs in [`po/`](po/README.md). The generated
template is [`po/onda.pot`](po/onda.pot); add `po/<locale>.po` files for new
languages. `zig build extract-translations` refreshes the template,
`zig build check-translations` validates catalogs, and normal builds compile
and install them to `share/locale/<locale>/LC_MESSAGES/onda.mo`. English source
strings are the fallback, so no `en.po` is needed.

Architecture diagram: [`docs/ONDA.mmd`](docs/ONDA.mmd).

## License

GPL-3.0-only. See [`LICENSE`](LICENSE).
