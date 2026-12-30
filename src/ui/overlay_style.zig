// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const appearance = @import("../controller/appearance.zig");

/// libpearl 0.1.3 reserves USER+1 for components, USER+2 for the app sheet,
/// and USER+3 for layers. Keep onda's per-widget overrides at the app sheet.
pub const priority: c_uint = gtk.STYLE_PROVIDER_PRIORITY_USER + 2;

/// `--onda-opacity` is the Controls opacity setting, `--onda-text-opacity` is for
/// pages, `--onda-layer-opacity` for the panel on top of a page, and
/// `--onda-menu-opacity` for menus, which some compositors blend much brighter.
/// The settings screen's sample has the unsaved values.
const stylesheet =
    \\.onda-overlay {
    \\  --onda-opacity: 1;
    \\  --onda-text-opacity: 1;
    \\  --onda-layer-opacity: 1;
    \\  --onda-menu-opacity: 1;
    \\  --onda-blur: none;
    \\  --onda-bar-blur: none;
    \\  --onda-fade: 0;
    \\  --onda-track: 0.24;
    \\}
    \\.onda-fades {
    \\  opacity: var(--onda-fade);
    \\}
    \\.onda-fade {
    \\  opacity: 0;
    \\  transition: opacity 160ms ease-in;
    \\}
    \\.onda-fade.onda-fade-shown {
    \\  opacity: 1;
    \\  transition: opacity 200ms ease;
    \\}
    \\.onda-fade-top,
    \\.onda-fade-bottom {
    \\  min-height: 116px;
    \\}
    \\.onda-fade-top {
    \\  background-image: linear-gradient(to bottom, var(--pearl-surface) 45%, alpha(var(--pearl-surface), 0.7) 62%, alpha(var(--pearl-surface), 0.25) 82%, alpha(var(--pearl-surface), 0));
    \\}
    \\.onda-fade-bottom {
    \\  background-image: linear-gradient(to top, var(--pearl-surface) 55%, alpha(var(--pearl-surface), 0.7) 70%, alpha(var(--pearl-surface), 0.25) 86%, alpha(var(--pearl-surface), 0));
    \\}
    \\.onda-fade-side {
    \\  min-width: 420px;
    \\  background-image: linear-gradient(to left, var(--pearl-surface) 77%, alpha(var(--pearl-surface), 0.7) 84%, alpha(var(--pearl-surface), 0.25) 93%, alpha(var(--pearl-surface), 0));
    \\}
    \\.onda-fade-side:dir(rtl) {
    \\  background-image: linear-gradient(to right, var(--pearl-surface) 77%, alpha(var(--pearl-surface), 0.7) 84%, alpha(var(--pearl-surface), 0.25) 93%, alpha(var(--pearl-surface), 0));
    \\}
    \\.onda-top-bar {
    \\  background: alpha(var(--pearl-container), var(--onda-opacity));
    \\  backdrop-filter: var(--onda-bar-blur);
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateY(0px);
    \\  opacity: 1;
    \\  color: var(--pearl-text);
    \\  min-height: 46px;
    \\  padding: 0 12px;
    \\  border-bottom: none;
    \\  box-shadow: none;
    \\}
    \\.onda-top-bar.onda-topbar-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateY(-72px);
    \\  opacity: 0;
    \\}
    \\.onda-overlay.onda-docked > .onda-top-bar,
    \\.onda-overlay.onda-docked > .onda-control-bar {
    \\  --onda-opacity: 1;
    \\  --onda-bar-blur: none;
    \\  --onda-track: 0.24;
    \\}
    \\.onda-top-bar .onda-top-bar-title {
    \\  font-weight: 600;
    \\  margin-left: 6px;
    \\}
    \\.onda-top-bar button.pearl-icon {
    \\  background: transparent;
    \\  color: var(--pearl-text);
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
    \\.onda-top-bar windowcontrols {
    \\  margin: 0;
    \\}
    \\.onda-top-bar windowcontrols > button {
    \\  background: transparent;
    \\  border: none;
    \\  box-shadow: none;
    \\  padding: 0;
    \\  color: var(--pearl-text);
    \\}
    \\.onda-top-bar windowcontrols > button > image {
    \\  -gtk-icon-size: 20px;
    \\  padding: 9px;
    \\  background: transparent;
    \\}
    \\.onda-top-bar windowcontrols > button:hover > image {
    \\  background: alpha(var(--pearl-text), 0.08);
    \\}
    \\.onda-top-bar windowcontrols > button:active > image {
    \\  background: alpha(var(--pearl-text), 0.14);
    \\}
    \\.onda-top-bar windowcontrols > button.close:hover {
    \\  color: var(--pearl-error);
    \\}
    \\.onda-top-bar windowcontrols > button.close:hover > image {
    \\  background: var(--pearl-error-container);
    \\}
    \\.onda-control-bar {
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateY(0px);
    \\  opacity: 1;
    \\}
    \\.onda-control-bar.onda-controls-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateY(74px);
    \\  opacity: 0;
    \\}
    \\.onda-control-row {
    \\  padding: 6px 14px 0;
    \\  color: var(--pearl-text);
    \\}
    \\.onda-control-row button.pearl-icon {
    \\  padding: 6px;
    \\}
    \\.onda-control-row button.pearl-icon:hover {
    \\  background: alpha(var(--pearl-text), 0.1);
    \\  color: var(--pearl-text);
    \\}
    \\.onda-control-row button.pearl-icon:disabled {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\  border-color: transparent;
    \\  opacity: 0.38;
    \\}
    \\.onda-control-row button.pearl-icon.pearl-media-primary {
    \\  padding: 9px;
    \\  margin: 0 4px;
    \\}
    \\.onda-control-row button.pearl-icon.pearl-media-primary:hover {
    \\  background: mix(var(--pearl-primary), var(--pearl-on-primary), 0.1);
    \\  color: var(--pearl-on-primary);
    \\}
    \\.onda-time {
    \\  margin-left: 12px;
    \\  min-width: 132px;
    \\  font-variant-numeric: tabular-nums;
    \\}
    \\.onda-time-elapsed {
    \\  font-weight: 600;
    \\}
    \\.onda-volume {
    \\  margin-right: 8px;
    \\}
    \\.onda-volume scale {
    \\  padding: 8px 0;
    \\}
    \\.onda-volume scale trough {
    \\  min-height: 4px;
    \\  background: mix(var(--pearl-container), var(--pearl-text), var(--onda-track));
    \\}
    \\.onda-volume scale highlight {
    \\  min-height: 4px;
    \\  background: var(--pearl-text);
    \\}
    \\.onda-volume scale slider {
    \\  min-width: 12px;
    \\  min-height: 12px;
    \\  margin: -4px 0;
    \\  border: none;
    \\  background: var(--pearl-text);
    \\  opacity: 0;
    \\}
    \\.onda-volume:hover scale slider,
    \\.onda-volume scale:focus-visible slider {
    \\  opacity: 1;
    \\}
    \\.onda-volume scale:disabled {
    \\  opacity: 0.38;
    \\}
    \\scale.onda-seek-input {
    \\  padding: 0;
    \\  opacity: 0;
    \\}
    \\.onda-seek-bubble {
    \\  background: alpha(var(--pearl-high), var(--onda-menu-opacity));
    \\  color: var(--pearl-text);
    \\  border-radius: 8px;
    \\  padding: 3px 10px;
    \\  font-weight: 600;
    \\  font-variant-numeric: tabular-nums;
    \\}
    \\.onda-welcome-title {
    \\  color: var(--pearl-text);
    \\  font-size: 1.43em;
    \\  font-weight: 600;
    \\  letter-spacing: -0.2px;
    \\}
    \\button.onda-welcome-open {
    \\  padding: 10px 22px;
    \\  border-radius: 999px;
    \\  font-weight: 600;
    \\}
    \\.onda-playlist-panel {
    \\  background: alpha(var(--pearl-low), var(--onda-opacity));
    \\  color: var(--pearl-text);
    \\  transition: transform 250ms cubic-bezier(0.25, 1, 0.5, 1), opacity 200ms ease;
    \\  transform: translateX(0px);
    \\  opacity: 1;
    \\}
    \\.onda-playlist-panel.onda-playlist-hidden {
    \\  transition: transform 200ms cubic-bezier(0.4, 0, 1, 1), opacity 160ms ease-in;
    \\  transform: translateX(330px);
    \\  opacity: 0;
    \\}
    \\.onda-playlist-content {
    \\  padding: 10px 8px 16px;
    \\}
    \\.onda-playlist-header {
    \\  padding: 0 4px 0 12px;
    \\}
    \\.onda-playlist-header button.pearl-icon {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\  border-radius: 999px;
    \\  padding: 6px;
    \\}
    \\.onda-playlist-header button.pearl-icon:hover {
    \\  background: alpha(var(--pearl-text), 0.1);
    \\}
    \\.onda-playlist-list {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\}
    \\.onda-playlist-list .pearl-list-row {
    \\  min-height: 26px;
    \\}
    \\.onda-playlist-list row:selected {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\}
    \\.onda-playlist-list row:hover,
    \\.onda-playlist-list row:focus-within {
    \\  background: alpha(var(--pearl-text), 0.08);
    \\}
    \\.onda-playlist-list row:hover .onda-playlist-title,
    \\.onda-playlist-list row:focus-within .onda-playlist-title {
    \\  margin-right: 60px;
    \\}
    \\.onda-playlist-marker {
    \\  min-width: 24px;
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-playlist-index {
    \\  font-variant-numeric: tabular-nums;
    \\}
    \\.onda-playlist-panel .onda-playlist-current {
    \\  color: var(--pearl-primary);
    \\  font-weight: 600;
    \\}
    \\.onda-playlist-actions {
    \\  color: var(--pearl-secondary);
    \\  padding-left: 10px;
    \\  opacity: 0;
    \\}
    \\.onda-playlist-list row:hover .onda-playlist-actions,
    \\.onda-playlist-list row:focus-within .onda-playlist-actions {
    \\  opacity: 1;
    \\}
    \\.onda-playlist-actions button.pearl-icon {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\  border-radius: 999px;
    \\  min-width: 16px;
    \\  min-height: 16px;
    \\  padding: 4px;
    \\}
    \\.onda-playlist-actions button.pearl-icon:hover {
    \\  background: alpha(var(--pearl-text), 0.1);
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
    \\.onda-track-popover {
    \\  --onda-menu-opacity: 1;
    \\}
    \\@keyframes onda-track-popover-in {
    \\  from {
    \\    opacity: 0;
    \\    transform: translateY(8px);
    \\  }
    \\  to {
    \\    opacity: 1;
    \\    transform: translateY(0px);
    \\  }
    \\}
    \\.onda-track-popover.onda-track-popover-open > contents {
    \\  animation: onda-track-popover-in 180ms cubic-bezier(0.25, 1, 0.5, 1);
    \\}
    \\.onda-track-popover > contents {
    \\  background: alpha(var(--pearl-container), var(--onda-menu-opacity));
    \\}
    \\.onda-track-popover scrolledwindow,
    \\.onda-track-popover scrolledwindow > viewport,
    \\.onda-track-popover .onda-track-menu {
    \\  background: transparent;
    \\}
    \\.onda-track-popover .pearl-menu-item {
    \\  background: transparent;
    \\  border-color: transparent;
    \\  box-shadow: none;
    \\  color: var(--pearl-text);
    \\}
    \\.onda-track-popover .pearl-menu-item:hover {
    \\  background: alpha(var(--pearl-text), 0.1);
    \\}
    \\.onda-overlay .pearl-state {
    \\  background: alpha(var(--pearl-low), var(--onda-text-opacity));
    \\}
    \\.onda-toast {
    \\  background: alpha(var(--pearl-container), var(--onda-text-opacity));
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
    \\  --onda-settings-field: alpha(var(--pearl-outline), 0.1);
    \\  background: none;
    \\  color: var(--pearl-text);
    \\  transition: backdrop-filter 180ms ease;
    \\}
    \\.onda-settings-screen:not(.onda-settings-hidden) {
    \\  backdrop-filter: var(--onda-blur);
    \\}
    \\.onda-settings-shell {
    \\  background: alpha(var(--pearl-low), var(--onda-text-opacity));
    \\  transition: transform 240ms cubic-bezier(0.25, 1, 0.5, 1), opacity 180ms ease;
    \\  transform: translateY(0px);
    \\  opacity: 1;
    \\}
    \\.onda-settings-hidden > .onda-settings-shell {
    \\  transition: transform 180ms cubic-bezier(0.4, 0, 1, 1), opacity 140ms ease-in;
    \\  transform: translateY(16px);
    \\  opacity: 0;
    \\}
    \\.onda-settings-screen .pearl-secondary {
    \\  font-size: 0.92em;
    \\}
    \\.onda-settings-screen button,
    \\.onda-settings-screen entry,
    \\.onda-settings-screen spinbutton {
    \\  border-radius: 8px;
    \\}
    \\.onda-settings-sidebar {
    \\  min-width: 252px;
    \\}
    \\.onda-settings-sidebar-header {
    \\  min-height: 34px;
    \\  padding: 6px 20px 6px 17px;
    \\  margin: 19px 0 6px;
    \\}
    \\.onda-settings-sidebar-header button.pearl-icon {
    \\  background: transparent;
    \\  border-color: transparent;
    \\  padding: 6px;
    \\}
    \\.onda-settings-sidebar-header button.pearl-icon:hover,
    \\.onda-settings-screen button.onda-settings-nav-item:hover {
    \\  background: alpha(var(--pearl-text), 0.08);
    \\}
    \\.onda-settings-sidebar-title {
    \\  font-size: 15px;
    \\  font-weight: 700;
    \\}
    \\.onda-settings-nav {
    \\  padding: 0 20px 18px 12px;
    \\}
    \\.onda-settings-screen .onda-settings-nav-group {
    \\  font-size: 0.86em;
    \\  font-weight: 600;
    \\  margin: 12px 12px 4px;
    \\}
    \\.onda-settings-screen button.onda-settings-nav-item {
    \\  background: transparent;
    \\  color: var(--pearl-text);
    \\  border: none;
    \\  padding: 0 12px;
    \\  min-height: 44px;
    \\  box-shadow: none;
    \\}
    \\.onda-settings-nav-item label {
    \\  font-weight: normal;
    \\}
    \\.onda-settings-screen button.onda-settings-nav-item:checked {
    \\  background: var(--pearl-primary-container);
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-settings-nav-item image {
    \\  color: var(--pearl-primary);
    \\}
    \\.onda-settings-content {
    \\  background: alpha(var(--pearl-container), var(--onda-layer-opacity));
    \\  border: 1px solid alpha(var(--pearl-outline), 0.25);
    \\  border-radius: 24px;
    \\  margin: 0 28px 16px 0;
    \\}
    \\.onda-settings-title-strip {
    \\  min-height: 16px;
    \\}
    \\.onda-settings-header {
    \\  padding: 12px 30px 16px;
    \\}
    \\.onda-settings-heading {
    \\  font-size: 2em;
    \\  font-weight: 500;
    \\  letter-spacing: -0.6px;
    \\}
    \\.onda-settings-screen button.onda-settings-close {
    \\  background: var(--pearl-high);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.25);
    \\  border-radius: 999px;
    \\  margin: 8px;
    \\  padding: 5px;
    \\  min-width: 18px;
    \\  min-height: 18px;
    \\}
    \\.onda-settings-screen button.onda-settings-close:hover {
    \\  background: mix(var(--pearl-high), var(--pearl-text), 0.12);
    \\}
    \\.onda-settings-close image {
    \\  -gtk-icon-size: 16px;
    \\}
    \\.onda-settings-page {
    \\  padding: 0 30px 24px;
    \\}
    \\.onda-settings-section {
    \\  margin: 18px 6px 0;
    \\}
    \\.onda-settings-section:first-child {
    \\  margin-top: 0;
    \\}
    \\.onda-settings-section-title {
    \\  font-size: 1.2em;
    \\  font-weight: 600;
    \\}
    \\.onda-settings-card {
    \\  background: var(--pearl-high);
    \\  border-radius: 14px;
    \\}
    \\.onda-settings-card .settings-form-row {
    \\  padding: 10px 20px;
    \\}
    \\.onda-settings-card .settings-form-row > flowboxchild {
    \\  padding: 0;
    \\}
    \\.onda-settings-card .settings-form-row + .settings-form-row {
    \\  border-top: 1px solid alpha(var(--pearl-outline), 0.2);
    \\}
    \\.onda-settings-card .settings-row-title {
    \\  font-weight: 500;
    \\}
    \\.onda-settings-card-body {
    \\  padding: 16px 20px 20px;
    \\}
    \\.onda-settings-card scale trough {
    \\  background: mix(var(--pearl-high), var(--pearl-text), 0.24);
    \\}
    \\.onda-settings-card entry,
    \\.onda-settings-card spinbutton,
    \\.onda-settings-card dropdown > button,
    \\.onda-settings-card button.onda-settings-add-option,
    \\.onda-settings-card button.onda-settings-option-remove {
    \\  background: var(--onda-settings-field);
    \\  color: var(--pearl-text);
    \\  border: 1px solid alpha(var(--pearl-outline), 0.15);
    \\  box-shadow: none;
    \\}
    \\.onda-settings-card entry:focus-within,
    \\.onda-settings-card spinbutton:focus-within {
    \\  border-color: var(--pearl-primary);
    \\}
    \\.onda-settings-card dropdown > button:hover,
    \\.onda-settings-card button.onda-settings-add-option:hover,
    \\.onda-settings-card button.onda-settings-option-remove:hover {
    \\  background: alpha(var(--pearl-outline), 0.18);
    \\}
    \\.onda-settings-footer {
    \\  border-top: 1px solid alpha(var(--pearl-outline), 0.25);
    \\  padding: 9px 24px;
    \\}
    \\.onda-settings-footer button {
    \\  padding: 4px 14px;
    \\}
    \\.onda-settings-screen .onda-settings-error {
    \\  color: var(--pearl-error);
    \\}
    \\.onda-settings-compact .onda-settings-sidebar {
    \\  min-width: 212px;
    \\}
    \\.onda-settings-compact .onda-settings-content,
    \\.onda-settings-narrow .onda-settings-content {
    \\  margin: 0 12px 12px 0;
    \\  border-radius: 18px;
    \\}
    \\.onda-settings-compact .onda-settings-title-strip,
    \\.onda-settings-narrow .onda-settings-title-strip {
    \\  min-height: 12px;
    \\}
    \\.onda-settings-compact .onda-settings-header,
    \\.onda-settings-narrow .onda-settings-header {
    \\  padding: 8px 20px 16px;
    \\}
    \\.onda-settings-compact .onda-settings-page,
    \\.onda-settings-narrow .onda-settings-page {
    \\  padding: 0 20px 18px;
    \\}
    \\.onda-settings-narrow .onda-settings-sidebar {
    \\  min-width: 0;
    \\}
    \\.onda-settings-narrow .onda-settings-sidebar-header {
    \\  padding: 6px;
    \\}
    \\.onda-settings-narrow .onda-settings-nav {
    \\  padding: 0 6px 12px;
    \\}
    \\.onda-settings-narrow button.onda-settings-nav-item {
    \\  padding: 0 7px;
    \\}
    \\.onda-settings-narrow .onda-settings-card .settings-form-row {
    \\  padding: 10px 14px;
    \\}
    \\.onda-opacity-sample {
    \\  padding: 12px 20px 16px;
    \\}
    \\.onda-opacity-picture {
    \\  border-radius: 14px;
    \\}
    \\.pearl-reduced-motion .onda-fade,
    \\.pearl-reduced-motion .onda-top-bar,
    \\.pearl-reduced-motion .onda-control-bar,
    \\.pearl-reduced-motion .onda-playlist-panel,
    \\.pearl-reduced-motion .onda-settings-screen,
    \\.pearl-reduced-motion .onda-settings-shell {
    \\  transition: none;
    \\  animation: none;
    \\}
;

/// How much of the video a fade and the background on it cover together.
const cover = 0.65;

/// Height of the bottom fade where it is strong enough to dim subtitles.
pub const fade_reach: c_int = 100;

/// How strong a fade has to be for text on it and a background of `percent` opacity
/// to be readable over any video.
pub fn fadeStrength(percent: u8) f64 {
    const opacity = @as(f64, @floatFromInt(percent)) / 100;
    return if (opacity >= cover) 0 else 1 - (1 - cover) / (1 - opacity);
}

/// How far the empty part of a slider is from its background to its text color.
/// Bright video behind the background needs more than the `solid` amount.
pub fn trackAmount(solid: f64, opacity: f64) f64 {
    return solid + 0.3 * @min(1, (1 - opacity) / (1 - cover));
}

/// Scope of the palette from `overVideo`.
pub const over_video_class = "onda-over-video";

/// Whether controls at `percent` opacity need the colors from `overVideo`: below
/// half, a light background no longer makes up for dark text on dark video.
pub fn needsOverVideo(palette: pearl.theme.Palette, percent: u8) bool {
    if (percent >= 50) return false;
    return !isBright(palette.text);
}

fn isBright(value: []const u8) bool {
    var buffer: [64]u8 = undefined;
    const text = std.mem.printSentinel(&buffer, "{s}", .{value}, 0) catch return true;
    var color: gdk.RGBA = undefined;
    if (color.parse(text.ptr) == 0) return true;
    return appearance.fromTextColor(color.f_red, color.f_green, color.f_blue) == .dark;
}

/// The dark palette, with the accent of a light one if it has a bright color.
pub fn overVideo(palette: pearl.theme.Palette) pearl.theme.Palette {
    var result = pearl.theme.dark;
    if (std.mem.eql(u8, palette.primary, pearl.theme.light.primary) or !isBright(palette.primary_container)) return result;
    result.primary = palette.primary_container;
    result.on_primary = palette.on_container;
    result.primary_container = palette.primary;
    result.on_container = palette.on_primary;
    return result;
}

pub fn setOverVideo(widget: *gtk.Widget, on: bool) void {
    if (on) widget.addCssClass(over_video_class) else widget.removeCssClass(over_video_class);
}

pub const OverlayStyle = struct {
    display: *gdk.Display,
    provider: *gtk.CssProvider,
    /// Added last, so its values win at the same priority.
    opacity_provider: *gtk.CssProvider,
    opacity: u8 = 100,
    /// Has the palette of `over_video_class`.
    palette_provider: *gtk.CssProvider,
    sample_opacity: u8 = 100,

    pub fn init(display: *gdk.Display) OverlayStyle {
        const provider = gtk.CssProvider.new();
        provider.loadFromString(stylesheet);
        gtk.StyleContext.addProviderForDisplay(display, provider.as(gtk.StyleProvider), priority);
        const palette_provider = gtk.CssProvider.new();
        gtk.StyleContext.addProviderForDisplay(display, palette_provider.as(gtk.StyleProvider), priority);
        const opacity_provider = gtk.CssProvider.new();
        gtk.StyleContext.addProviderForDisplay(display, opacity_provider.as(gtk.StyleProvider), priority);
        return .{ .display = display, .provider = provider, .opacity_provider = opacity_provider, .palette_provider = palette_provider };
    }

    pub fn setPalette(self: *OverlayStyle, allocator: std.mem.Allocator, palette: pearl.theme.Palette) void {
        const vars = pearl.theme.paletteVars(allocator, over_video_class, overVideo(palette)) catch return;
        defer allocator.free(vars);
        const sheet = allocator.dupeSentinel(u8, vars, 0) catch return;
        defer allocator.free(sheet);
        self.palette_provider.loadFromString(sheet);
    }

    /// The control strip draws its own background and is not styled here.
    pub fn setOpacity(self: *OverlayStyle, percent: u8) void {
        if (self.opacity == percent) return;
        self.opacity = percent;
        self.load();
    }

    /// The sample follows the slider before the value is saved.
    pub fn setSampleOpacity(self: *OverlayStyle, percent: u8) void {
        if (self.sample_opacity == percent) return;
        self.sample_opacity = percent;
        self.load();
    }

    fn load(self: *OverlayStyle) void {
        var buffer: [1024]u8 = undefined;
        const css = opacityCss(&buffer, self.opacity, self.sample_opacity) catch return;
        self.opacity_provider.loadFromString(css);
    }

    fn opacityCss(buffer: []u8, percent: u8, sample_percent: u8) ![:0]const u8 {
        // GTK before 4.22 ignores backdrop-filter. It has no effect on a widget that
        // is fading, so the settings screen's children fade and the top bar only slides.
        // The popover is its own surface, so it sets its opacity on the popover
        // itself rather than inheriting it from .onda-overlay through the button.
        // Compositors blend that surface in linear light, which makes the dark menu
        // lighter than the bars at the same alpha; bend the curve so it matches
        // their visible darkness while still following the controls opacity.
        const opacity = @as(f64, @floatFromInt(percent)) / 100;
        const menu_opacity = 1 - std.math.pow(f64, 1 - opacity, 1.8);
        return std.mem.printSentinel(
            buffer,
            ".onda-overlay {{ {f} }}\n" ++
                ".onda-track-popover {{ --onda-menu-opacity: {d:.3}; }}\n" ++
                ".onda-opacity-sample {{ {f} }}\n{s}",
            .{
                Values{ .percent = percent },
                menu_opacity,
                Values{ .percent = sample_percent },
                if (percent < 100)
                    // Muted text is too faint over the video.
                    ".onda-control-row, .onda-playlist-panel { --pearl-secondary: var(--pearl-text); }\n" ++
                        ".onda-top-bar.onda-topbar-hidden { opacity: 1; }\n"
                else
                    "",
            },
            0,
        );
    }

    const Values = struct {
        percent: u8,

        pub fn format(self: Values, writer: *std.Io.Writer) std.Io.Writer.Error!void {
            const opacity = @as(f64, @floatFromInt(self.percent)) / 100;
            // Halfway to solid, so pages of small text stay readable over the video.
            try writer.print("--onda-opacity: {d:.2}; --onda-text-opacity: {d:.3}; --onda-layer-opacity: {d:.3}; --onda-menu-opacity: {d:.3};", .{
                opacity,
                (1 + opacity) / 2,
                (1 + 3 * opacity) / 4,
                (9 + opacity) / 10,
            });
            if (self.percent == 100) return writer.writeAll(" --onda-blur: none; --onda-bar-blur: none; --onda-fade: 0; --onda-track: 0.24;");
            // The bar's blur goes away with its background.
            try writer.print(" --onda-blur: blur(24px); --onda-bar-blur: blur({d}px); --onda-fade: {d:.3}; --onda-track: {d:.3};", .{
                @min(24, self.percent),
                fadeStrength(self.percent),
                trackAmount(0.24, opacity),
            });
        }
    };

    pub fn deinit(self: *OverlayStyle) void {
        gtk.StyleContext.removeProviderForDisplay(self.display, self.palette_provider.as(gtk.StyleProvider));
        self.palette_provider.unref();
        gtk.StyleContext.removeProviderForDisplay(self.display, self.opacity_provider.as(gtk.StyleProvider));
        self.opacity_provider.unref();
        gtk.StyleContext.removeProviderForDisplay(self.display, self.provider.as(gtk.StyleProvider));
        self.provider.unref();
    }
};

test "opacity rules fit the buffer" {
    var buffer: [1024]u8 = undefined;
    const solid = try OverlayStyle.opacityCss(&buffer, 100, 100);
    try std.testing.expect(std.mem.startsWith(u8, solid, ".onda-overlay { --onda-opacity: 1.00; --onda-text-opacity: 1.000; --onda-layer-opacity: 1.000; --onda-menu-opacity: 1.000; --onda-blur: none; --onda-bar-blur: none; --onda-fade: 0; --onda-track: 0.24; }"));
    try std.testing.expect(std.mem.indexOf(u8, solid, ".onda-track-popover { --onda-menu-opacity: 1.000; }") != null);
    const clear = try OverlayStyle.opacityCss(&buffer, 0, 1);
    try std.testing.expect(std.mem.startsWith(u8, clear, ".onda-overlay { --onda-opacity: 0.00; --onda-text-opacity: 0.500; --onda-layer-opacity: 0.250; --onda-menu-opacity: 0.900; --onda-blur: blur(24px); --onda-bar-blur: blur(0px); --onda-fade: 0.650; --onda-track: 0.540;"));
    try std.testing.expect(std.mem.indexOf(u8, clear, ".onda-track-popover { --onda-menu-opacity: 0.000; }") != null);
    const medium = try OverlayStyle.opacityCss(&buffer, 80, 80);
    try std.testing.expect(std.mem.indexOf(u8, medium, ".onda-track-popover { --onda-menu-opacity: 0.945; }") != null);
}

test "only a light palette at low opacity changes over video" {
    try std.testing.expect(needsOverVideo(pearl.theme.light, 0));
    try std.testing.expect(needsOverVideo(pearl.theme.light, 49));
    try std.testing.expect(!needsOverVideo(pearl.theme.light, 50));
    try std.testing.expect(!needsOverVideo(pearl.theme.dark, 0));

    try std.testing.expectEqualDeep(pearl.theme.dark, overVideo(pearl.theme.light));
    var green = pearl.theme.light;
    green.primary = "#006d3b";
    green.primary_container = "#98f7b5";
    const colors = overVideo(green);
    try std.testing.expectEqualStrings(green.primary_container, colors.primary);
    try std.testing.expectEqualStrings(pearl.theme.dark.text, colors.text);

    green.primary_container = "#00391c";
    try std.testing.expectEqualStrings(pearl.theme.dark.primary, overVideo(green).primary);
}

test "the fade makes up for a missing background" {
    try std.testing.expectApproxEqAbs(0.65, fadeStrength(0), 0.001);
    try std.testing.expectApproxEqAbs(0.3, fadeStrength(50), 0.001);
    try std.testing.expectEqual(0, fadeStrength(65));
    try std.testing.expectEqual(0, fadeStrength(100));
}

test "an empty track stands out more over video" {
    try std.testing.expectEqual(0.3, trackAmount(0.3, 1));
    try std.testing.expectApproxEqAbs(0.6, trackAmount(0.3, 0.65), 0.001);
    try std.testing.expectApproxEqAbs(0.6, trackAmount(0.3, 0), 0.001);
}

test "overlay style declarations compile" {
    _ = stylesheet;
}
