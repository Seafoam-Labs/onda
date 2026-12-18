// SPDX-License-Identifier: GPL-3.0-only

const gdk = @import("gdk4");
const gtk = @import("gtk4");

pub const priority: c_uint = 602;

const stylesheet =
    \\.onda-top-bar {
    \\  background: var(--pearl-container);
    \\  color: var(--pearl-text);
    \\  min-height: 46px;
    \\  padding: 0 12px;
    \\  border-bottom: 1px solid alpha(var(--pearl-outline), 0.22);
    \\  box-shadow: none;
    \\}
    \\.onda-top-bar .onda-top-bar-brand {
    \\  font-weight: 600;
    \\}
    \\.onda-top-bar .onda-top-bar-brand image {
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-top-bar .onda-top-bar-title {
    \\  font-weight: 600;
    \\}
    \\.onda-top-bar button.pearl-icon {
    \\  background: transparent;
    \\  border: 1px solid transparent;
    \\  box-shadow: none;
    \\  min-width: 24px;
    \\  min-height: 24px;
    \\  padding: 6px;
    \\}
    \\.onda-top-bar button.pearl-icon:hover {
    \\  background: alpha(var(--pearl-text), 0.08);
    \\}
    \\.onda-top-bar button.pearl-icon:active {
    \\  background: alpha(var(--pearl-text), 0.14);
    \\}
    \\.onda-top-bar button.pearl-icon:checked {
    \\  background: var(--pearl-primary-container);
    \\  color: var(--pearl-on-container);
    \\}
    \\.onda-top-bar windowcontrols button {
    \\  background: transparent;
    \\  border: 1px solid transparent;
    \\  box-shadow: none;
    \\  min-width: 28px;
    \\  min-height: 28px;
    \\  padding: 0;
    \\}
    \\.onda-top-bar windowcontrols button:hover {
    \\  background: alpha(var(--pearl-text), 0.08);
    \\}
    \\.onda-top-bar-overlay {
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateY(0px);
    \\  opacity: 1;
    \\}
    \\.onda-top-bar-overlay.onda-topbar-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateY(-72px);
    \\  opacity: 0;
    \\}
    \\.onda-control-bar {
    \\  background: alpha(var(--pearl-container), 0.94);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.32);
    \\  border-radius: 18px;
    \\  padding: 14px 18px;
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-surface), 0.45);
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateY(0px);
    \\  opacity: 1;
    \\}
    \\.onda-control-bar.onda-controls-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateY(260px);
    \\  opacity: 0;
    \\}
    \\.pearl-light .onda-control-bar {
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-outline), 0.45);
    \\}
    \\.onda-control-bar .pearl-secondary {
    \\  color: var(--pearl-text);
    \\}
    \\.onda-control-bar scale trough {
    \\  background: alpha(var(--pearl-text), 0.22);
    \\}
    \\.onda-playlist-panel {
    \\  background: alpha(var(--pearl-container), 0.94);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.32);
    \\  border-radius: 18px;
    \\  padding: 14px;
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-surface), 0.45);
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateX(0px);
    \\  opacity: 1;
    \\}
    \\.onda-playlist-panel.onda-playlist-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateX(360px);
    \\  opacity: 0;
    \\}
    \\.pearl-light .onda-playlist-panel {
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-outline), 0.45);
    \\}
    \\.onda-playlist-panel .pearl-secondary {
    \\  color: var(--pearl-text);
    \\}
    \\.onda-playlist-panel row:selected .pearl-secondary {
    \\  color: var(--pearl-on-container);
    \\}
    \\.onda-playlist-index {
    \\  min-width: 24px;
    \\  font-variant-numeric: tabular-nums;
    \\}
    \\.onda-track-menu .pearl-menu-item image {
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-toast {
    \\  background: alpha(var(--pearl-container), 0.94);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.32);
    \\  border-radius: 999px;
    \\  padding: 10px 18px;
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-surface), 0.45);
    \\}
    \\.pearl-light .onda-toast {
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-outline), 0.45);
    \\}
    \\.onda-toast label {
    \\  color: var(--pearl-text);
    \\}
    \\.onda-preferences-panel {
    \\  background: alpha(var(--pearl-container), 0.94);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.32);
    \\  border-radius: 18px;
    \\  padding: 14px;
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-surface), 0.45);
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateX(0px);
    \\  opacity: 1;
    \\}
    \\.onda-preferences-panel.onda-preferences-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateX(-360px);
    \\  opacity: 0;
    \\}
    \\.pearl-light .onda-preferences-panel {
    \\  box-shadow: 0 6px 20px 0 alpha(var(--pearl-outline), 0.45);
    \\}
    \\.onda-preferences-panel .pearl-secondary {
    \\  color: var(--pearl-text);
    \\}
    \\.onda-preferences-error {
    \\  color: var(--pearl-error);
    \\}
;

pub const OverlayStyle = struct {
    display: *gdk.Display,
    provider: *gtk.CssProvider,

    pub fn init(display: *gdk.Display) OverlayStyle {
        const provider = gtk.CssProvider.new();
        provider.loadFromString(stylesheet);
        gtk.StyleContext.addProviderForDisplay(display, provider.as(gtk.StyleProvider), priority);
        return .{ .display = display, .provider = provider };
    }

    pub fn deinit(self: *OverlayStyle) void {
        gtk.StyleContext.removeProviderForDisplay(self.display, self.provider.as(gtk.StyleProvider));
        self.provider.unref();
    }
};

test "overlay style declarations compile" {
    _ = stylesheet;
}
