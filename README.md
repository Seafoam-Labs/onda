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

Architecture diagram: [`docs/ONDA.mmd`](docs/ONDA.mmd).

## License

GPL-3.0-only. See [`LICENSE`](LICENSE).
