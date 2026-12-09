# Vendor Windows driver

The official Windows driver for this sensor, used as the specification for the
Linux driver. The package is proprietary: the files live only under
`reference/vendor/` (gitignored) and are **never committed** to this repo.

## Package

| Field | Value |
|-------|-------|
| Original archive | `Synaptics-FORCED-10x64-Toshiba_6.0.26.1125_00D4-drp.zip` (removed after extraction) |
| Local path | `reference/vendor/Synaptics/FORCED/10x64/Toshiba_6.0.26.1125_00D4/` |
| Source | downloaded by the owner from a driver site; file name says `FORCED 10x64 Toshiba` |
| Driver version | `6.0.26.1125` |
| Driver date | 2023-07-13 (`DriverVer`), DLLs 2023-08-07 |

## INF

`synaWudfBioUsbUwp.inf`:

- `Class=Biometric`, `ClassGuid={53D29EF7-377C-4D14-864B-EB3A85769359}`
- `Provider=%SYNAUMDF%` (Synaptics)
- Hardware ID: `USB\VID_06CB&PID_00D4` (the only ID in the INF)
- UMDF WBDI USB driver, `UmdfService=synaWudfBioUsb125`, with `WinUsb` as a
  lower filter (`Needs=WINUSB.NT`)
- Device name string `%WBDIUsbDeviceName%` ("Synaptics UWP WBDI")

## Files

| File | Size | SHA-256 |
|------|------|---------|
| `synaWudfBioUsb125.dll` | 1719720 | `9749c7dd95ac1313e068fd6d661640d359c763f46fe6ef27da61d71326fcd62e` |
| `synaFpAdapter125.dll` | 192040 | `e9b2d1e9ce609d126a52c2d2271a14d4c4758510ffaf15f08c3c93f445acb308` |
| `synaWudfBioUsbUwp.inf` | 10615 | `980adc13f240c38dfdfc78541f7864b83ee5a2d22eaabcb513f7dc2f8782dc1f` |
| `synaumdf.cat` | 13709 | `8a0806e141e6e937a08c11cdef3a0cc5b67188e21bb997be9d52de980a42a157` |

## Why build 125 matters

`synaTudorMiS/rev/notes/usb-id-survey.md` surveyed builds 104, 105, 110, 111,
117, 123, 127, 128, 136, 139, 154, 164, 167 and 171 - **125 is not among them**.
It sits between the Kensington 123 and the 127/128 line. It is the exact DLL
that drives `06cb:00d4`, so it is the primary specification.

Initial `strings` survey of `synaWudfBioUsb125.dll`:

- Tudor family: it contains the `VCSFW_CMD_*` name table (40 names), e.g.
  `GET_VERSION`, `GET_STARTINFO`, `GET_CERTIFICATE_EX`, `PAIR`-adjacent
  storage/DB2 commands, `FRAME_ACQ`, `FRAME_READ`, `FRAME_STATE_GET`,
  `EVENT_CONFIG`, `EVENT_READ`, `IDENTIFY_WBF*`, `LED_EX2`, `PROVISION`,
  `RESET_OWNERSHIP`, `TAKE_OWNERSHIP_EX2`, `BOOTLDR_PATCH`, `EXTSIG`.
- Transport: `CBiometricDeviceUSB::*` and WinUSB/wdf pipe functions, i.e. the
  same WinUSB bulk+interrupt layout as the sensor exposes.
- Version resource strings are not plain text; the version above comes from
  the INF and the archive name.

## Next analysis steps

1. Import `synaWudfBioUsb125.dll` into Ghidra/rizin and locate the USB command
   sender and the `VCSFW_CMD_*` ID table (the same approach as
   `synaTudorMiS/rev/FINDINGS.md`).
2. Check the sensor public key table for fw 10.1 / 10.2 / 10.10 keys and
   compare with `synatlsmoc`'s `sensor_public_keys.h`.
3. Compare the TLS handshake and pairing container code with `synaTudorMiS`.
