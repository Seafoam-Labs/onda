// SPDX-License-Identifier: GPL-3.0-only

//! Release identity injected by the build system (-Dversion). Packaging and
//! release builds supply the tag or VCS version; the default is build.zig.zon.
const injected = @import("onda_version").string;

pub const string: [:0]const u8 = injected[0..injected.len :0];
