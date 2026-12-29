# Asahi Battery Ultra Playbook (Fedora Asahi Remix 42)

## Baseline facts from this machine
- Power stack already in place: `tuned` + `tuned-ppd` (no `power-profiles-daemon`, no `tlp`).
- Active profile: `powersave`.
- PCIe ASPM policy: `powersupersave`.
- Bluetooth is soft-blocked.
- Battery health is about `77%` of design capacity (`~53.2 Wh` full vs `~69.3 Wh` design).

## Highest-impact actions first
1. Cut active app load (largest win right now).
   - Your current sessions show heavy CPU use from `kitty` and `brave`, which can push drain to ~12-27W.
   - Close/park heavy tabs, stop background terminals, avoid constant video playback.
2. Force lower display power.
   - Keep brightness at the minimum usable.
   - Lock internal panel refresh to 60Hz on battery in Hyprland:
     - `monitor=eDP-1,3024x1890@60,0x1079,auto`
3. Enable browser battery features.
   - In Brave settings, enable **Energy Saver** and **Memory Saver**.
4. Add aggressive idle handling in Hyprland.
   - Install and configure `hypridle` to blank display fast and suspend sooner.

## Safe command checklist

### One-command toggle (with before/after measurement)
```bash
/home/sdm/code/ultra-battery-toggle.sh toggle 10 2
```
Other commands:
```bash
/home/sdm/code/ultra-battery-toggle.sh status
/home/sdm/code/ultra-battery-toggle.sh apply 10 2
/home/sdm/code/ultra-battery-toggle.sh revert 10 2
/home/sdm/code/ultra-battery-toggle.sh measure 20 3
```

### Verify current state
```bash
/home/sdm/code/asahi-battery-audit.sh 20 3
```

### Keep tuned profile correct
```bash
sudo tuned-adm profile powersave
```

### Optional: reduce kernel workqueue overhead (small but free gain)
Runtime:
```bash
echo Y | sudo tee /sys/module/workqueue/parameters/power_efficient
```
Revert:
```bash
echo N | sudo tee /sys/module/workqueue/parameters/power_efficient
```

### Optional: disable Bluetooth fully when unused
```bash
rfkill block bluetooth
```
Re-enable:
```bash
rfkill unblock bluetooth
```

## Asahi-specific caution
- Your system ships with an override that disables autosuspend for the GL9755 SD controller.
- File: `/usr/lib/udev/hwdb.d/65-autosuspend-override-asahi.hwdb`
- Do not blindly force autosuspend for that controller unless you are ready to test stability/resume behavior.

## Measurement loop (A/B test each tweak)
1. Run baseline audit:
```bash
/home/sdm/code/asahi-battery-audit.sh 20 3
```
2. Apply one tweak.
3. Run the audit again.
4. Keep only tweaks that reduce `avg_W` in your real workload.
