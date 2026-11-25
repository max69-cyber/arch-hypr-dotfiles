# Plymouth boot theme

Restore the saved theme on Arch Linux with Plymouth installed and the
`plymouth` mkinitcpio hook already configured. Run from this directory.

```bash
sudo cp -R hyprland-mac-style /usr/share/plymouth/themes/
sudo plymouth-set-default-theme hyprland-mac-style
sudo mkinitcpio -p linux
```

On this machine, the `linux` preset rebuilds the unified kernel image and
retains its separate Arch splash image.
