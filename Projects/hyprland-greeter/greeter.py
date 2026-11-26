#!/usr/bin/python3
"""A single-user graphical greeter for greetd."""

import argparse
import json
import os
from pathlib import Path
import re
import socket
import struct
import sys
from threading import Thread
import time

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk


PALETTE_PATH = Path("/var/lib/desktop-wallpaper/colors.json")
FALLBACK_COLORS = {
    "primary": "#c5d2e0",
    "secondary": "#8fa2b8",
    "surface_container": "#090c13",
    "outline": "#1c2c48",
    "on_surface": "#c5d2e0",
    "error": "#dc2626",
}
CSS = """
window { background: #111111; }
picture.wallpaper { filter: blur(7px) brightness(0.35); transform: scale(1.025); }
.clock {
    font-family: "Adwaita Sans", sans-serif;
    font-size: 189px;
    font-weight: 900;
    letter-spacing: 3.4px;
    color: @login_primary;
}
.date {
    font-family: "Adwaita Sans", sans-serif;
    font-size: 30px;
    font-weight: 900;
    color: @login_secondary;
}
entry.password {
    background: alpha(@login_surface_container, 0.8);
    border: 1px solid @login_outline;
    border-radius: 23px;
    box-shadow: none;
    outline: none;
    color: @login_on_surface;
    caret-color: @login_on_surface;
    padding: 0 16px;
}
entry.password placeholder { color: @login_secondary; }
entry.password:focus-within { border-color: @login_outline; }
entry.password:disabled { border-color: @login_primary; }
entry.password.error { border-color: @login_error; }
.message { color: @login_error; }
"""


def login_css():
    colors = FALLBACK_COLORS.copy()
    try:
        palette = json.loads(PALETTE_PATH.read_text())
    except (OSError, ValueError):
        palette = {}
    if isinstance(palette, dict):
        for role in colors:
            value = palette.get(role)
            if isinstance(value, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", value):
                colors[role] = value
    declarations = "\n".join(f"@define-color login_{role} {color};" for role, color in colors.items())
    return declarations + "\n" + CSS


class Greetd:
    def __init__(self, path):
        self.socket = socket.socket(socket.AF_UNIX)
        self.socket.settimeout(45)
        self.socket.connect(path)
        self.reader = self.socket.makefile("rb")

    def request(self, kind, **fields):
        payload = json.dumps({"type": kind, **fields}).encode()
        self.socket.sendall(struct.pack("=I", len(payload)) + payload)
        header = self.reader.read(4)
        if len(header) != 4:
            raise OSError("greetd closed the connection")
        size, = struct.unpack("=I", header)
        if not 0 < size <= 1024 * 1024:
            raise ValueError("Invalid greetd message length")
        body = self.reader.read(size)
        if len(body) != size:
            raise OSError("Incomplete greetd response")
        return json.loads(body)

    def close(self):
        self.reader.close()
        self.socket.close()


class Greeter(Gtk.Application):
    def __init__(self, username, wallpaper, preview):
        super().__init__(
            application_id="local.hyprland.Greeter", flags=Gio.ApplicationFlags.NON_UNIQUE
        )
        self.username = username
        self.wallpaper = wallpaper
        self.preview = preview
        self.client = None
        self.awaiting_answer = False

    def do_activate(self):
        self.window = Gtk.ApplicationWindow(application=self)
        self.window.set_title("Hyprland Login")
        self.window.set_decorated(False)
        self.window.set_default_size(1280, 800)
        self.window.set_deletable(self.preview)

        settings = Gtk.Settings.get_default()
        settings.set_property("gtk-cursor-theme-name", "GreeterCompact")
        settings.set_property("gtk-cursor-theme-size", 16)
        styles = Gtk.CssProvider()
        styles.load_from_string(login_css())
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), styles, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        layout = Gtk.Overlay()
        wallpaper = Gtk.Picture.new_for_filename(str(self.wallpaper))
        wallpaper.set_content_fit(Gtk.ContentFit.COVER)
        wallpaper.set_can_shrink(True)
        wallpaper.add_css_class("wallpaper")
        layout.set_child(wallpaper)

        self.clock = self.centered_label(layout, "clock", 232)
        self.date = self.centered_label(layout, "date", 102)
        self.update_time()
        GLib.timeout_add_seconds(1, self.update_time)

        self.password = Gtk.Entry()
        self.password.add_css_class("password")
        self.password.set_visibility(False)
        self.password.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        self.password.set_placeholder_text("Password")
        self.password.set_alignment(0.5)
        self.password.set_width_chars(1)
        self.password.set_size_request(220, 46)
        self.password.set_halign(Gtk.Align.CENTER)
        self.password.set_valign(Gtk.Align.END)
        self.password.set_margin_bottom(70)
        self.password.connect("activate", self.submit)
        layout.add_overlay(self.password)

        self.message = Gtk.Label()
        self.message.add_css_class("message")
        self.message.set_wrap(True)
        self.message.set_max_width_chars(50)
        self.message.set_justify(Gtk.Justification.CENTER)
        self.message.set_halign(Gtk.Align.CENTER)
        self.message.set_valign(Gtk.Align.END)
        self.message.set_margin_bottom(128)
        layout.add_overlay(self.message)
        self.window.set_child(layout)
        self.set_cursors()
        if not self.preview:
            self.window.fullscreen()
        self.window.present()
        self.password.grab_focus()
        if not self.preview:
            self.run_request(None)

    def set_cursors(self):
        assets = Path("/usr/local/share/icons/GreeterCompact")

        def load(name, x, y):
            texture = Gdk.Texture.new_from_filename(str(assets / f"{name}.png"))
            return Gdk.Cursor.new_from_texture(texture, x, y, None)

        try:
            arrow = load("left_ptr_26", 3, 2)
            text = load("text_24", 11, 12)
        except GLib.Error:
            return

        self.window.set_cursor(arrow)
        self.password.set_cursor(text)
        child = self.password.get_first_child()
        while child is not None:
            if isinstance(child, Gtk.Text):
                child.set_cursor(text)
                child.connect("notify::cursor", self.restore_text_cursor, text)
            child = child.get_next_sibling()

    @staticmethod
    def restore_text_cursor(widget, _property, cursor):
        current = widget.get_cursor()
        # Gtk.Text restores the named cursor when the mouse moves after typing.
        if current is not None and current.get_name() == "text":
            widget.set_cursor(cursor)

    @staticmethod
    def centered_label(layout, style, offset):
        label = Gtk.Label()
        label.add_css_class(style)
        label.set_halign(Gtk.Align.CENTER)
        label.set_valign(Gtk.Align.CENTER)
        label.set_margin_bottom(2 * offset)
        layout.add_overlay(label)
        return label

    def update_time(self):
        now = time.localtime()
        self.clock.set_text(time.strftime("%I:%M", now))
        self.date.set_text(time.strftime("%A, %d %B", now))
        return GLib.SOURCE_CONTINUE

    def submit(self, entry):
        value = entry.get_text()
        entry.set_text("")
        if self.preview:
            self.message.set_text("Layout preview")
            return
        self.run_request(value if self.awaiting_answer else None)

    def run_request(self, answer):
        self.password.remove_css_class("error")
        self.password.set_sensitive(False)
        Thread(target=self.authenticate, args=(answer,), daemon=True).start()

    def authenticate(self, answer):
        try:
            if self.client is None:
                self.client = Greetd(os.environ["GREETD_SOCK"])
            if answer is None:
                reply = self.client.request("create_session", username=self.username)
            else:
                reply = self.client.request("post_auth_message_response", response=answer)

            notice = ""
            while reply["type"] == "auth_message":
                kind = reply["auth_message_type"]
                prompt = reply["auth_message"].strip()
                if kind in ("secret", "visible"):
                    GLib.idle_add(self.show_prompt, prompt, kind == "secret", notice)
                    return
                if kind not in ("info", "error"):
                    raise ValueError("Unknown authentication message")
                notice = prompt
                reply = self.client.request("post_auth_message_response", response=None)

            if reply["type"] == "success":
                reply = self.client.request(
                    "start_session",
                    cmd=[
                        "/usr/bin/systemd-cat", "--identifier=hyprland-login", "--",
                        "/usr/bin/start-hyprland",
                    ],
                    env=["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=Hyprland",
                         "XDG_SESSION_DESKTOP=Hyprland"],
                )
                if reply["type"] == "success":
                    self.client.close()
                    GLib.idle_add(self.quit)
                    return

            failed_password = reply.get("error_type") == "auth_error"
            self.client.request("cancel_session")
            if failed_password:
                reply = self.client.request("create_session", username=self.username)
                if reply.get("auth_message_type") == "secret":
                    GLib.idle_add(self.show_prompt, "Password", True, "Incorrect password", True)
                    return
            GLib.idle_add(self.show_error, "Could not start the session. Press Enter to retry.")
        except (OSError, KeyError, ValueError) as error:
            print(f"Greeter connection error: {type(error).__name__}", file=sys.stderr)
            if self.client is not None:
                self.client.close()
                self.client = None
            GLib.idle_add(self.show_error, "Could not connect to greetd. Press Enter to retry.")

    def show_prompt(self, prompt, secret, notice, failed=False):
        self.awaiting_answer = True
        self.password.set_visibility(not secret)
        self.password.set_input_purpose(
            Gtk.InputPurpose.PASSWORD if secret else Gtk.InputPurpose.FREE_FORM
        )
        self.password.set_placeholder_text(prompt.rstrip(":") or "Password")
        self.message.set_text(notice)
        self.password.set_sensitive(True)
        if failed:
            self.password.add_css_class("error")
        self.password.grab_focus()

    def show_error(self, message):
        self.show_prompt("Retry", True, message, failed=True)
        self.awaiting_answer = False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--user", default="rayxaus")
    parser.add_argument("--wallpaper", type=Path, default=Path(
        "/var/lib/desktop-wallpaper/current-wallpaper.jpg"
    ))
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args()
    if not args.preview and "GREETD_SOCK" not in os.environ:
        parser.error("GREETD_SOCK is missing. Use --preview to check the layout.")
    return Greeter(args.user, args.wallpaper, args.preview).run([sys.argv[0]])


if __name__ == "__main__":
    raise SystemExit(main())
