# Monitor Input Switch

Switch monitor inputs on Windows using DDC/CI. Learn a preset by selecting the input on each monitor and saving the current selection. The script records inputs by Windows display ID, so monitors can use different input codes and can share a model name.

Enable DDC/CI on the monitors and run the script on the PC sending the commands. Each monitor must accept commands over that PC's video connection when you want to switch it. Learning skips displays that cannot report an input. Use extended desktop mode if Windows is mirroring the displays.

## Learn and switch

Run these commands from a PowerShell prompt in the repository. Select the Windows input on each monitor before learning the first preset. When the second command starts its countdown, select the dock input on each monitor and wait for the capture.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Switch-MonitorInputs.ps1 -Destination Windows -Learn
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Switch-MonitorInputs.ps1 -Destination Dock -Learn -DelaySeconds 30
```

Apply a preset with the same destination name.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Switch-MonitorInputs.ps1 -Destination Windows
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Switch-MonitorInputs.ps1 -Destination Dock
```

Choose any preset name using letters, numbers, hyphens, or underscores, starting with a letter or number. Add `-Preview` to check the targets without sending a switch command. Presets live in `Presets/` and the latest run writes to `Last switch.txt`. Learn a preset again if you replace a monitor or change its connection. If you are upgrading from the old `DockInputs.json` format, capture both presets once.

The ASUS ROG Swift OLED PG32UCWM was tested with a dock over USB-C. The monitor reported DDC/CI input code `0x1A` (26).

## Set brightness

List the connected monitors that report DDC/CI brightness, then use the listed `Id` to set a level from 0 to 100 percent.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ".\Set-MonitorBrightness.ps1 -List | Format-List Name,Level,Id"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Set-MonitorBrightness.ps1 -MonitorId '<Id from the list>' -Level 40
```

Brightness uses the same Windows display IDs as the learned input presets. The list also includes newly connected displays that support brightness. The ASUS VG27AQ appears as **VG27A** and uses the standard DDC/CI brightness control.

## Optional Windows shortcuts

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\New-StreamDeckShortcuts.ps1
```

Answer **y** or **yes** to generate brightness shortcuts. Enter the numbers of the monitors you want, such as **2** or **1,2**. Enter comma-separated brightness levels, or press Enter for **20,40,60,80,100**. The generator creates one shortcut per selected monitor and level.

Use the shortcuts directly, or assign the switching and brightness shortcuts to **System → Open** keys in Stream Deck. They launch PowerShell hidden and exit when the script finishes. Windows may show a brief console flash at startup. The learning shortcuts use a visible console to show the capture result.

The generated shortcuts, presets, and status log are ignored by Git. If you move the repository, regenerate the shortcuts and update any saved paths to them.
