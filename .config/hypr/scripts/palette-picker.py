#!/usr/bin/env python3

import json
import re
from pathlib import Path
from tempfile import TemporaryDirectory

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, GObject, Gtk, Pango


PRESETS = {
    "tonal-spot": "Balanced palette",
    "neutral": "Muted colors",
    "vibrant": "Vivid accents",
    "expressive": "Contrasting hues",
    "fruit-salad": "Shifted hues",
    "fidelity": "Close to the source color",
    "content": "Built around the source hue",
    "rainbow": "Varied accents",
    "monochrome": "Grayscale",
    "smart": "Automatic palette",
}
PRESET_NAMES = list(PRESETS)
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp"}
GALLERY = Path.home() / "Pictures/Wallpapers"
CURRENT = Path("/var/lib/desktop-wallpaper/current-wallpaper.jpg")
STATE = Path.home() / ".config/matugen/scheme"
WALLPAPER_SCRIPT = Path(__file__).with_name("set-wallpaper.sh")

PALETTE_FILE = Path.home() / ".config/quickshell/colors.json"
DEFAULT_COLORS = {
    "primary": "#a9c7ff",
    "on_primary": "#14305d",
    "surface": "#121318",
    "surface_container": "#202127",
    "on_surface": "#e3e2e9",
}
APP_STYLE = """
window.wallpaper-picker {
    --picker-chrome: color-mix(in srgb, @picker_surface_container 96%, @picker_primary 4%);
    --picker-control: color-mix(in srgb, @picker_surface_container 88%, @picker_primary 12%);
    --picker-control-hover: color-mix(in srgb, @picker_surface_container 80%, @picker_primary 20%);
    --picker-line: color-mix(in srgb, @picker_surface_container 72%, @picker_on_surface 28%);
    background: color-mix(in srgb, @picker_surface 95%, @picker_primary 5%);
    color: @picker_on_surface;
}

.wallpaper-picker headerbar,
.wallpaper-picker actionbar,
.wallpaper-picker actionbar > revealer > box {
    background: var(--picker-chrome);
    color: @picker_on_surface;
    border-color: var(--picker-line);
    box-shadow: none;
}

.wallpaper-picker button.wallpaper-secondary,
.wallpaper-picker dropdown > button,
.wallpaper-picker entry.wallpaper-zoom {
    background: var(--picker-control);
    color: @picker_on_surface;
    border-color: var(--picker-line);
    box-shadow: none;
    text-shadow: none;
}

.wallpaper-picker button.wallpaper-secondary:hover,
.wallpaper-picker dropdown > button:hover,
.wallpaper-picker dropdown > button:checked {
    background: var(--picker-control-hover);
}

.wallpaper-picker button.wallpaper-close {
    min-width: 32px;
    min-height: 32px;
    padding: 0;
    background: transparent;
    color: @picker_on_surface;
    border: none;
    border-radius: 50%;
    box-shadow: none;
}

.wallpaper-picker button.wallpaper-close > image {
    background: transparent;
    color: inherit;
    box-shadow: none;
}

.wallpaper-picker button.wallpaper-close:hover {
    background: var(--picker-control-hover);
}

.wallpaper-picker entry.wallpaper-zoom:focus-within {
    border-color: @picker_primary;
    caret-color: @picker_on_surface;
}

.wallpaper-picker button.wallpaper-secondary:disabled {
    opacity: 0.45;
}

.wallpaper-picker dropdown popover > contents {
    background: var(--picker-chrome);
    color: @picker_on_surface;
    border-color: var(--picker-line);
}

.wallpaper-picker dropdown popover modelbutton:hover,
.wallpaper-picker dropdown popover row:hover {
    background: var(--picker-control-hover);
}

.wallpaper-picker paned.horizontal > separator {
    --picker-divider: color-mix(in srgb, @picker_on_surface 14%, @picker_surface 86%);
    min-width: 5px;
    margin: 12px 0;
    background: linear-gradient(var(--picker-divider), var(--picker-divider)) center / 1px 100% no-repeat;
    border: 0;
    box-shadow: none;
}

.wallpaper-picker flowboxchild:selected {
    background-color: color-mix(in srgb, @picker_surface 76%, @picker_primary 24%);
    color: @picker_on_surface;
}

.wallpaper-picker button.wallpaper-apply {
    background: @picker_primary;
    color: @picker_on_primary;
    border-color: @picker_primary;
    box-shadow: none;
    text-shadow: none;
}

.wallpaper-picker button.wallpaper-apply:hover {
    background-color: color-mix(in srgb, @picker_primary 88%, @picker_on_primary 12%);
}

.wallpaper-picker button.wallpaper-apply:disabled {
    opacity: 0.6;
}
"""


class WallpaperThumbnail(GObject.Object, Gdk.Paintable):
    # Keep the logical tile compact while retaining a sharp HiDPI texture.
    def __init__(self, texture, zoom):
        super().__init__()
        self.texture = texture
        self.set_zoom(zoom)

    def set_zoom(self, zoom):
        width, height = self.texture.get_width(), self.texture.get_height()
        scale = min(166 / width, 120 / height) * zoom
        self.width = max(1, round(width * scale))
        self.height = max(1, round(height * scale))
        self.invalidate_size()

    def do_get_intrinsic_width(self):
        return self.width

    def do_get_intrinsic_height(self):
        return self.height

    def do_get_intrinsic_aspect_ratio(self):
        return self.texture.get_width() / self.texture.get_height()

    def do_snapshot(self, snapshot, width, height):
        self.texture.snapshot(snapshot, width, height)


class WallpaperPicker(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="local.hyprland.PalettePicker")
        self.wallpaper = None
        self.preview_timer = 0
        self.preview_process = None

    def do_activate(self):
        if window := self.get_active_window():
            window.present()
            return

        window = Gtk.ApplicationWindow(application=self, title="Wallpapers and Palette")
        window.set_default_size(1060, 660)
        window.add_css_class("wallpaper-picker")
        self.theme_provider = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_display(
            window.get_display(), self.theme_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )
        self.reload_theme()
        header = Gtk.HeaderBar(show_title_buttons=False)
        self.close_button = Gtk.Button(
            icon_name="window-close-symbolic", tooltip_text="Close",
            halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER, margin_end=1,
        )
        self.close_button.add_css_class("wallpaper-close")
        self.close_button.connect("clicked", lambda _button: window.close())
        header.pack_end(self.close_button)
        open_file = Gtk.Button(label="Open Image…")
        open_file.add_css_class("wallpaper-secondary")
        open_file.connect("clicked", self.open_file, window)
        header.pack_start(open_file)
        window.set_titlebar(header)

        layout = Gtk.Paned(orientation=Gtk.Orientation.HORIZONTAL, position=570)
        layout.set_shrink_start_child(False)
        layout.set_shrink_end_child(False)
        layout.set_vexpand(True)
        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        content.append(layout)
        content.append(self.build_zoom_bar())
        window.set_child(content)

        self.gallery = Gtk.FlowBox(
            selection_mode=Gtk.SelectionMode.SINGLE, homogeneous=True,
            min_children_per_line=1, max_children_per_line=8,
            column_spacing=8, row_spacing=8,
        )
        self.gallery.set_valign(Gtk.Align.START)
        self.gallery.connect("selected-children-changed", self.gallery_selected)
        self.set_margins(self.gallery, 12)
        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroller.set_child(self.gallery)
        layout.set_start_child(scroller)

        controls = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.set_margins(controls, 18)
        # Match the gallery's 12 px margin plus the tile's 3 px padding.
        controls.set_margin_start(15)
        layout.set_end_child(controls)

        self.picture = Gtk.Picture(content_fit=Gtk.ContentFit.CONTAIN, can_shrink=True)
        self.picture.set_size_request(300, 220)
        controls.append(self.picture)
        image_row = Gtk.Box(spacing=8)
        self.filename = Gtk.Label(ellipsize=Pango.EllipsizeMode.MIDDLE, hexpand=True, xalign=0)
        image_row.append(self.filename)
        current = Gtk.Button(label="Current Wallpaper")
        current.add_css_class("wallpaper-secondary")
        current.connect("clicked", lambda _button: self.use_current())
        image_row.append(current)
        controls.append(image_row)

        controls.append(Gtk.Label(label="Matugen Preset", xalign=0))
        self.presets = Gtk.DropDown.new_from_strings(
            [f"{name} — {description}" for name, description in PRESETS.items()]
        )
        preset = STATE.read_text().strip() if STATE.is_file() else "expressive"
        self.presets.set_selected(PRESET_NAMES.index(preset) if preset in PRESETS else 0)
        self.presets.connect("notify::selected", self.queue_preview)
        controls.append(self.presets)
        self.swatches = Gtk.Label(xalign=0, selectable=True)
        controls.append(self.swatches)

        self.apply_button = Gtk.Button(label="Apply")
        self.apply_button.add_css_class("wallpaper-apply")
        self.apply_button.connect("clicked", self.apply)
        controls.append(self.apply_button)
        self.status = Gtk.Label(wrap=True, xalign=0)
        controls.append(self.status)
        window.set_default_widget(self.apply_button)

        self.preview_directory = TemporaryDirectory(prefix="wallpaper-previews-")
        self.preview_config = Path(self.preview_directory.name) / "matugen.toml"
        self.preview_config.write_text("[config]\n\n[templates]\n")

        self.select_wallpaper(None)
        window.present()
        if GALLERY.is_dir():
            paths = sorted(
                (p for p in GALLERY.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_SUFFIXES),
                key=lambda p: p.name.casefold(),
            )
            for path in paths:
                self.add_thumbnail(path)

    def reload_theme(self):
        colors = DEFAULT_COLORS.copy()
        try:
            palette = json.loads(PALETTE_FILE.read_text())
        except (OSError, ValueError):
            palette = {}
        if isinstance(palette, dict):
            for role in colors:
                value = palette.get(role)
                if isinstance(value, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", value):
                    colors[role] = value
        definitions = "\n".join(f"@define-color picker_{role} {value};" for role, value in colors.items())
        self.theme_provider.load_from_string(definitions + "\n" + APP_STYLE)

    @staticmethod
    def set_margins(widget, margin):
        widget.set_margin_top(margin)
        widget.set_margin_bottom(margin)
        widget.set_margin_start(margin)
        widget.set_margin_end(margin)

    def add_thumbnail(self, path):
        try:
            thumbnail = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path), 480, 320, True)
        except GLib.Error:
            return
        picture = Gtk.Picture(
            paintable=WallpaperThumbnail(Gdk.Texture.new_for_pixbuf(thumbnail), self.zoom.get_value() / 100),
            content_fit=Gtk.ContentFit.CONTAIN,
            can_shrink=True,
        )
        self.size_thumbnail(picture)
        label = Gtk.Label(label=path.stem, ellipsize=Pango.EllipsizeMode.MIDDLE, max_width_chars=16)
        tile = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        tile.append(picture)
        tile.append(label)
        item = Gtk.FlowBoxChild(child=tile, tooltip_text=path.name)
        item.wallpaper_path = path
        self.gallery.append(item)

    def build_zoom_bar(self):
        self.zoom = Gtk.Adjustment(value=100, lower=65, upper=200, step_increment=5)
        bar = Gtk.ActionBar()
        controls = Gtk.Box()
        controls.add_css_class("linked")

        self.zoom_out = Gtk.Button(icon_name="list-remove-symbolic", tooltip_text="Smaller thumbnails")
        self.zoom_in = Gtk.Button(icon_name="list-add-symbolic", tooltip_text="Larger thumbnails")
        self.zoom_out.add_css_class("wallpaper-secondary")
        self.zoom_in.add_css_class("wallpaper-secondary")
        self.zoom_out.connect("clicked", lambda _button: self.step_zoom(-1))
        self.zoom_in.connect("clicked", lambda _button: self.step_zoom(1))

        self.zoom_entry = Gtk.Entry(
            text="100%", width_chars=5, max_width_chars=5, max_length=5,
            xalign=0.5, tooltip_text="Thumbnail size from 65% to 200%",
        )
        self.zoom_entry.add_css_class("wallpaper-zoom")
        self.zoom_entry.connect("activate", lambda _entry: self.commit_zoom())
        focus = Gtk.EventControllerFocus()
        focus.connect("leave", lambda _focus: self.commit_zoom())
        self.zoom_entry.add_controller(focus)

        controls.append(self.zoom_out)
        controls.append(self.zoom_entry)
        controls.append(self.zoom_in)
        bar.pack_start(controls)
        self.zoom.connect("value-changed", self.resize_thumbnails)
        return bar

    def commit_zoom(self):
        entered = self.zoom_entry.get_text().strip().removesuffix("%").strip()
        try:
            self.zoom.set_value(int(entered))
        except ValueError:
            pass
        self.zoom_entry.set_text(f"{self.zoom.get_value():.0f}%")

    def step_zoom(self, direction):
        self.commit_zoom()
        self.zoom.set_value(self.zoom.get_value() + direction * self.zoom.get_step_increment())

    def size_thumbnail(self, picture):
        zoom = self.zoom.get_value() / 100
        picture.set_size_request(round(128 * zoom), round(120 * zoom))

    def resize_thumbnails(self, adjustment):
        value = adjustment.get_value()
        self.zoom_entry.set_text(f"{value:.0f}%")
        self.zoom_out.set_sensitive(value > adjustment.get_lower())
        self.zoom_in.set_sensitive(value < adjustment.get_upper())
        zoom = value / 100
        item = self.gallery.get_first_child()
        while item is not None:
            picture = item.get_child().get_first_child()
            picture.get_paintable().set_zoom(zoom)
            self.size_thumbnail(picture)
            item = item.get_next_sibling()

    def gallery_selected(self, gallery):
        selected = gallery.get_selected_children()
        if selected:
            self.select_wallpaper(selected[0].wallpaper_path)

    def use_current(self):
        self.gallery.unselect_all()
        self.select_wallpaper(None)

    def open_file(self, _button, window):
        dialog = Gtk.FileDialog(title="Choose an Image")
        if GALLERY.is_dir():
            dialog.set_initial_folder(Gio.File.new_for_path(str(GALLERY)))
        images = Gtk.FileFilter(name="Images")
        images.add_pixbuf_formats()
        filters = Gio.ListStore.new(Gtk.FileFilter)
        filters.append(images)
        dialog.set_filters(filters)
        dialog.open(window, None, self.file_opened)

    def file_opened(self, dialog, result):
        try:
            file = dialog.open_finish(result)
        except GLib.Error as error:
            if not error.matches(Gtk.DialogError.quark(), Gtk.DialogError.DISMISSED):
                self.status.set_text(error.message)
            return
        if path := file.get_path():
            self.gallery.unselect_all()
            self.select_wallpaper(Path(path))

    def select_wallpaper(self, path):
        self.wallpaper = path
        self.picture.set_filename(str(path or CURRENT))
        self.filename.set_text(path.name if path else "Current Wallpaper")
        self.status.set_text("")
        self.queue_preview()

    def queue_preview(self, *_args):
        if self.preview_timer:
            GLib.source_remove(self.preview_timer)
        self.preview_timer = GLib.timeout_add(150, self.update_preview)

    def update_preview(self):
        self.preview_timer = 0
        if self.preview_process:
            self.preview_process.force_exit()
        preset = PRESET_NAMES[self.presets.get_selected()]
        path = self.wallpaper or CURRENT
        self.swatches.set_text("Generating colors…")
        try:
            self.preview_process = Gio.Subprocess.new(
                ["matugen", "image", str(path), "-m", "dark", "-t", f"scheme-{preset}",
                 "--prefer", "saturation", "-c", str(self.preview_config), "-j", "hex"],
                Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE,
            )
            self.preview_process.communicate_utf8_async(None, None, self.preview_ready)
        except GLib.Error:
            self.swatches.set_text("Palette preview unavailable")
        return GLib.SOURCE_REMOVE

    def preview_ready(self, process, result):
        if process != self.preview_process:
            return
        self.preview_process = None
        try:
            _, stdout, _ = process.communicate_utf8_finish(result)
            colors = json.loads(stdout)["colors"]
            roles = ("primary", "secondary", "tertiary", "surface", "on_surface")
            swatches = [colors[role]["default"]["color"] for role in roles]
            squares = " ".join(
                f'<span foreground="{GLib.markup_escape_text(color)}" size="large">■</span>'
                for color in swatches
            )
            self.swatches.set_markup(f"{squares}  {GLib.markup_escape_text(swatches[0])}")
        except (GLib.Error, ValueError, KeyError):
            self.swatches.set_text("Palette preview unavailable")

    def apply(self, _button):
        preset = PRESET_NAMES[self.presets.get_selected()]
        args = [str(WALLPAPER_SCRIPT), "--scheme", preset]
        if self.wallpaper:
            args.append(str(self.wallpaper))
        self.apply_button.set_sensitive(False)
        self.status.set_text("Applying…")
        try:
            process = Gio.Subprocess.new(
                args, Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_PIPE
            )
            process.communicate_utf8_async(None, None, self.applied)
        except GLib.Error as error:
            self.status.set_text(error.message)
            self.apply_button.set_sensitive(True)

    def applied(self, process, result):
        try:
            _, _, stderr = process.communicate_utf8_finish(result)
            if process.get_successful():
                self.reload_theme()
                self.status.set_text("Applied")
            else:
                self.status.set_text(stderr.strip() or "Could not apply the wallpaper or palette.")
        except GLib.Error as error:
            self.status.set_text(error.message)
        finally:
            self.apply_button.set_sensitive(True)


if __name__ == "__main__":
    raise SystemExit(WallpaperPicker().run())
