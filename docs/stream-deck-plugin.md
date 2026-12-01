# Stream Deck Monitor Plugin

A Stream Deck plugin for setting external monitor brightness and switching video inputs over DDC/CI. The first release targets Windows x64. Configure actions in Stream Deck and see the verified result on the key.

## Key Actions

### Brightness

Select one monitor and choose **Set level** (a whole percentage from 0 to 100) or **Toggle levels** (two distinct percentages). Each toggle reads the current brightness. It applies the second level if the monitor is at the first level, and the first otherwise. Convert percentages using the monitor’s reported range and compare device values when toggling.

### Switch Input

Choose a **Monitor**, then choose an **Input** from its advertised DDC/CI capabilities. Show familiar labels such as **HDMI 1** and **DisplayPort**, and show raw codes for unknown inputs. For missing or incomplete lists, offer **Use current input** if readable and **Enter input code** for hexadecimal values. [Windows monitor configuration](https://learn.microsoft.com/en-us/windows/win32/monitor/using-the-low-level-monitor-configuration-functions) · [VCP input codes](https://microsoft.github.io/PowerToys/modules/powerdisplay/design/#why-we-need-an-mccs-capabilities-string-parser)

Use one **Switch Input** action per monitor in a **Multi Action** to switch several displays with one press. Enable `SupportedInMultiActions`. Stream Deck owns the parent key’s title and overlay, and the plugin logs each child’s result. [Action manifest](https://docs.elgato.com/streamdeck/sdk/references/manifest/#action) · [Multi Actions](https://help.elgato.com/hc/en-us/articles/360027960912-Elgato-Stream-Deck-Multi-Actions)

### Optional Key Text

Keep `UserTitleEnabled` enabled and omit the default title so an empty **Title** field gives an icon-only key. Offer **Show status text**, off by default. Use `setTitle` for the observed value and `setTitle(undefined)` to clear it when disabled. A custom title takes precedence. Keep status icons free of text. [Custom titles](https://help.elgato.com/hc/en-us/articles/360027958532-Elgato-Stream-Deck-Custom-Titles-for-Actions) · [Key title API](https://docs.elgato.com/streamdeck/sdk/guides/keys/#settitle)

## Configuration and Identity

Use `sdpi-select` data sources for the monitor and input dropdowns. On a monitor change, clear the input choice and refresh its list. Apply responses for the current monitor. Save the monitor reference, action values, and text preference per key. [Dynamic dropdowns](https://sdpi-components.dev/docs/helpers/data-source) · [SDK action settings](https://docs.elgato.com/streamdeck/sdk/guides/settings/)

Show friendly names and distinguish identical models in the picker. Save the device path and, when available, a hardware key made from the EDID manufacturer, product code, and serial. Prefer a usable text serial, with a valid numeric serial as a fallback. Reject blank and placeholder serials. [EDID serial data](https://learn.microsoft.com/en-us/windows/win32/wmicoreprov/wmimonitorid) · [VESA serial fields](https://glenwing.github.io/docs/VESA-EEDID-A2.pdf#page=22)

Use a unique path match unless the observed EDID conflicts with the saved hardware key. If the path is missing or conflicts, reconnect automatically through a single matching hardware key. Allow serial fallback only for keys that were unique at selection and remain unambiguous. If neither lookup is safe, show the display as unavailable and preserve the selection for reconnect or manual reselection.

## Runtime and DDC Interface

Use the Stream Deck TypeScript SDK and bundle one Rust helper from a single Cargo package. Launch it with Node’s `spawn`, `shell: false`, and `windowsHide: true`. Exchange JSON over stdin and stdout. Keep request handling, brightness conversion, toggles, retries, and readback in shared Rust code that uses the `ddc::Ddc` trait. [Node child processes](https://nodejs.org/api/child_process.html#child_processspawncommand-args-options) · [Rust DDC interface](https://docs.rs/ddc/latest/ddc/trait.Ddc.html)

Platform discovery returns a device path, label, optional hardware key, and DDC handle. On Windows, pair the device interface path with the physical DDC handle in the same `HMONITOR` enumeration and read the cached EDID for that device. Wrap the handle with `ddc-winapi`. Expose only unambiguous pairs. Share the path and hardware-key matching logic across platforms. [Windows monitor IDs](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-enumdisplaydevicesw) · [Rust handle wrapper](https://docs.rs/ddc-winapi/latest/ddc_winapi/struct.Monitor.html#method.new)

Declare Windows in the first manifest. Add discovery modules for macOS and Linux through the same interface. Treat Linux I²C device numbers as transient. [Platform manifest](https://docs.elgato.com/streamdeck/sdk/references/manifest/) · [Linux I²C device numbering](https://docs.kernel.org/i2c/dev-interface.html)

Every request except `List monitors` takes a monitor reference.

| Helper request | Inputs and result |
| --- | --- |
| List monitors | Return monitor references and names. Report support when a feature read establishes it. |
| Read brightness | Return current value and maximum for the selected monitor. Use VCP `0x10`. |
| Apply brightness | Accept one level or a toggle pair. Return the requested and observed values. |
| List inputs | Extract the advertised VCP `0x60` values from the capabilities string. |
| Read input | Return the current VCP `0x60` value. |
| Apply input | Write the selected VCP `0x60` value and attempt readback. |

For writes, return `verified`, `unverified`, or `failed` and the resolved monitor when available. Resolve targets against fresh discovery and release handles after each request. Fetch capability lists during configuration or manual refresh.

Serialize DDC requests so rapid toggles run in order. Skip writes when the value already matches. Bound retries and timeouts, and retry the same absolute write after a toggle chooses a level. Log failures with the operation, target, and OS error code when available.

## Feedback

Read status on `onWillAppear` and refresh affected visible keys after a command. Confirm writes with readback and use `showOk` for verified success. If an accepted input switch makes readback unavailable, record it as unverified. Use `showAlert` for unverified or failed commands, distinguish the outcomes in the plugin log, and show the outcome in the optional status title. [Action events](https://docs.elgato.com/streamdeck/sdk/guides/actions/) · [Key feedback](https://docs.elgato.com/streamdeck/sdk/guides/keys/)

## Implementation and Acceptance

1. **Build the Windows helper.** Test path changes, path reuse by a different display, and missing or duplicate serials. Verify brightness normalization, capability parsing, and input readback.
2. **Wire up the keys.** Verify that selecting a different monitor refreshes the input list and clears the old choice. Test manual input codes, custom titles, automatic status text, and icon-only keys.
3. **Verify on hardware.** Toggle brightness rapidly, switch inputs in both directions, and run a Multi Action with two monitors, including with one disconnected. Check readback, warning behavior, response time, and console-free operation.
4. **Package for Windows x64.** Bundle the helper and its dependencies in the `.streamDeckPlugin`. Test a clean install and verify both actions and monitor bindings after Stream Deck and Windows restarts. [Packaging command](https://docs.elgato.com/streamdeck/cli/commands/pack/)
