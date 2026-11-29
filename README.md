# Stream Deck Monitor Switch

Switch two monitors between a Windows desktop and a Thunderbolt dock using DDC/CI. The Stream Deck launches Windows PowerShell on the desktop, which sends the input commands over the desktop's display connections.

The script is configured for an ASUS VG27A and an ASUS ROG Swift PG32UCWM connected to the desktop over DisplayPort. Both monitors must have DDC/CI enabled and accept commands from the desktop connection while the dock is selected. To use other monitors, update their hardware-ID patterns and model names in `Switch-MonitorInputs.ps1`, along with the desktop input value if needed.

## Set up

1. Open a PowerShell prompt in the repository and generate the Windows shortcuts.

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\New-StreamDeckShortcuts.ps1
   ```

2. Add two **System → Open** actions in Stream Deck. Set their **App / File** fields to `Shortcuts\Switch to Windows.lnk` and `Shortcuts\Switch to Dock.lnk`.
3. Double-click `Shortcuts\Learn Dock Inputs.lnk`. During the 30-second countdown, select the dock on both monitors. The script reads the active input on each and saves the values to `DockInputs.json`.
4. Wait for the countdown to finish, then press **Switch to Windows**. Check that the setup window says **Dock inputs saved**, close it, and test both buttons.

Both switching shortcuts request a hidden PowerShell window and exit after the script finishes. A brief console flash is possible. Check `Last switch.txt` for the status of the most recent run.

Run the shortcut generator again if you move the repository, then update the paths in Stream Deck. The generated shortcuts, learned inputs, and status log are local to each setup and ignored by Git.

## Preview a command

Run either command from the repository to check the targets without switching monitor inputs. The dock preview uses your learned settings.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Switch-MonitorInputs.ps1 -Destination Windows -Preview
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Switch-MonitorInputs.ps1 -Destination Dock -Preview
```
