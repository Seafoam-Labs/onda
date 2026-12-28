# onda translations

`onda.pot` is the generated translation template. Do not edit it by hand.

English source strings live in `src/` and are the runtime fallback. No English
`.po` catalog is needed. A new language is added by placing a UTF-8
`<locale>.po` file in this directory, for example `de.po` or `pt_BR.po`.

## Workflow

- Change a user-facing string in `src/` through `i18n.tr("...")` or
  `i18n.format(..., "...", ...)` so it stays visible to the extractor.
- Regenerate the template after changing strings:

  ```sh
  zig build extract-translations
  ```

- Check the template and every `po/*.po` catalog:

  ```sh
  zig build check-translations
  ```

  `zig build test` also runs this check. It validates headers, placeholder
  compatibility, stale message ids, and that each catalog compiles.

- Build or install onda normally:

  ```sh
  zig build
  zig build install --prefix /tmp/onda-prefix
  ```

  Each `po/<locale>.po` is compiled to GNU MO and installed at
  `share/locale/<locale>/LC_MESSAGES/onda.mo`. At runtime Onda loads catalogs
  from `$XDG_DATA_HOME/locale/<locale>/LC_MESSAGES/onda.mo` and the
  `$XDG_DATA_DIRS/locale/<locale>/LC_MESSAGES/onda.mo` directories.

## Translating

Use any gettext PO editor (or Weblate). Keep the header fields, especially
`Content-Type: text/plain; charset=UTF-8` and `Plural-Forms` when the catalog
contains plural messages. Set `Language` to the locale code and
`X-Language-Name` to the language's own name (for example `Deutsch`); Onda
shows that name in Settings → Interface → Language, falling back to the locale
code when it is missing. The selected language is saved in preferences and
takes effect after restarting Onda. Keep every `{placeholder}` from the source
message; escaped literal braces are written `{{` and `}}`. The format checker
rejects translated messages that drop, add, or rename a placeholder.

`tools/i18n.zig` implements extraction, validation and PO-to-MO compilation in
Zig, so building onda does not require GNU gettext tools. It supports singular
messages and gettext plural entries (`msgid_plural` / `msgstr[n]`); message
contexts (`msgctxt`) are not supported by libpearl-i18n.
