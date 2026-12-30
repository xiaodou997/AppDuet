"""Finder layout for dmgbuild. All input paths are set by package.py."""
import os

app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents", "Resources", "DualMac.icns")
background = defines["background"]
format = "UDZO"
filesystem = "HFS+"
default_view = "icon-view"
window_rect = ((210, 150), (660, 466))
icon_locations = {"AppDuet.app": (158, 187), "Applications": (502, 187)}
# Do not set FinderInfo on signed bundles. It breaks strict signature validation.
hide_extensions = []
icon_size = 112
text_size = 14
show_toolbar = False
show_sidebar = False
show_status_bar = False
show_tab_view = False
show_pathbar = False
include_list_view_settings = False
