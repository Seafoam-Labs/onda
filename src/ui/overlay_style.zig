// SPDX-License-Identifier: GPL-3.0-only

const gdk = @import("gdk4");
const gtk = @import("gtk4");

/// libpearl 0.1.3 reserves USER+1 for components, USER+2 for the app sheet,
/// and USER+3 for layers. Keep onda's per-widget overrides at the app sheet.
pub const priority: c_uint = gtk.STYLE_PROVIDER_PRIORITY_USER + 2;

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
    \\.onda-playlist-panel .onda-playlist-handle {
    \\  color: var(--pearl-secondary);
    \\}
    \\.onda-playlist-panel row:selected .onda-playlist-handle {
    \\  color: var(--pearl-on-container);
    \\}
    \\.onda-playlist-panel .pearl-list-row.onda-playlist-dragging {
    \\  opacity: 0.55;
    \\}
    \\.onda-playlist-panel .pearl-list-row.onda-playlist-drop-before {
    \\  box-shadow: inset 0 2px 0 0 var(--pearl-primary);
    \\}
    \\.onda-playlist-panel .pearl-list-row.onda-playlist-drop-after {
    \\  box-shadow: inset 0 -2px 0 0 var(--pearl-primary);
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
    \\.onda-settings-screen {
    \\  background: var(--pearl-container);
    \\  color: var(--pearl-text);
    \\  transition: transform 240ms cubic-bezier(0.25, 1, 0.5, 1), opacity 180ms ease;
    \\  transform: translateY(0px);
    \\  opacity: 1;
    \\}
    \\.onda-settings-screen.onda-settings-hidden {
    \\  transition: transform 180ms cubic-bezier(0.4, 0, 1, 1), opacity 140ms ease-in;
    \\  transform: translateY(16px);
    \\  opacity: 0;
    \\}
    \\.onda-settings-sidebar {
    \\  background: var(--pearl-low);
    \\  border-right: 1px solid alpha(var(--pearl-outline), 0.18);
    \\}
    \\.onda-settings-sidebar-header {
    \\  padding: 20px 16px 10px;
    \\}
    \\.onda-settings-sidebar-title {
    \\  font-size: 1.35em;
    \\  font-weight: 600;
    \\  letter-spacing: -0.2px;
    \\}
    \\.onda-settings-nav {
    \\  padding: 0 10px 16px;
    \\}
    \\.onda-settings-nav-group {
    \\  font-size: 0.78em;
    \\  font-weight: 600;
    \\  letter-spacing: 0.8px;
    \\  padding: 14px 12px 6px;
    \\}
    \\.onda-settings-screen button.onda-settings-nav-item {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\  border: 1px solid var(--pearl-control-outline, transparent);
    \\  border-radius: var(--pearl-radius-control, 12px);
    \\  padding: 8px 12px;
    \\  min-height: 24px;
    \\  box-shadow: none;
    \\}
    \\.onda-settings-screen button.onda-settings-nav-item:hover {
    \\  background: var(--pearl-high);
    \\}
    \\.onda-settings-screen button.onda-settings-nav-item:checked {
    \\  background: var(--pearl-primary-container);
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-settings-nav-item image {
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-settings-main {
    \\  background: var(--pearl-container);
    \\}
    \\.onda-settings-header {
    \\  padding: 24px 24px 16px;
    \\}
    \\.onda-settings-heading {
    \\  font-size: 2em;
    \\  font-weight: 500;
    \\  letter-spacing: -0.6px;
    \\}
    \\.onda-settings-page {
    \\  padding: 0 24px 24px;
    \\}
    \\.onda-settings-card {
    \\  background: var(--pearl-high);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.15);
    \\  border-radius: 16px;
    \\  padding: 16px;
    \\  box-shadow: none;
    \\}
    \\.onda-settings-card entry {
    \\  background: var(--pearl-container);
    \\  color: var(--pearl-text);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.28);
    \\}
    \\.onda-settings-card button.onda-settings-add-option,
    \\.onda-settings-card button.onda-settings-option-remove {
    \\  background: var(--pearl-container);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.18);
    \\  box-shadow: none;
    \\}
    \\.onda-settings-card button.onda-settings-add-option:hover,
    \\.onda-settings-card button.onda-settings-option-remove:hover {
    \\  background: alpha(var(--pearl-primary), 0.16);
    \\}
    \\.onda-settings-footer {
    \\  border-top: 1px solid alpha(var(--pearl-outline), 0.18);
    \\  padding: 12px 24px;
    \\  background: var(--pearl-container);
    \\}
    \\.onda-settings-error {
    \\  color: var(--pearl-error);
    \\}
    \\.pearl-reduced-motion .onda-top-bar-overlay,
    \\.pearl-reduced-motion .onda-control-bar,
    \\.pearl-reduced-motion .onda-playlist-panel,
    \\.pearl-reduced-motion .onda-settings-screen {
    \\  transition: none;
    \\  animation: none;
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
