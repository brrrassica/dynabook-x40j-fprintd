# Reference source inventory

The reference trees are **not** committed: they live under `reference/`, which
is gitignored. This file records what was checked out and what it contains.

## synaTudorMiS

- Upstream: <https://github.com/vojtapl/synaTudorMiS>
- Local path: `reference/synaTudorMiS`
- Commit: `ad8c0a2a316c32a35ca9edb2bb4960bf302006d8` (2026-11-23, "Merge pull
  request #13 from kylosonic/fprintd-persistent-storage-fixes")
- Checkout: `git clone --depth 1 --filter=blob:none --sparse`, then
  `git sparse-checkout set libfprint pydrv rev` (11 MB without `.git`).

### What each directory is

| Path | Contents |
|------|----------|
| `libfprint/syna_tudor_moc/` | the actual libfprint driver (`synatlsmoc`): USB/TLS communication, pairing data, enroll/verify/identify, storage |
| `libfprint/DRIVER_ISSUES.md` | open driver issues and evidence-based fixes |
| `libfprint/*.patch` | fprintd patch for persistent pairing data |
| `pydrv/` | Python lab driver (`tudor` package); prototype only, not evidence |
| `pydrv/tudor/sensor/libnative/` | extracted Windows DLL code and `.asm` of `synaWudfBioUsb104.dll` functions |
| `rev/` | reverse-engineering notes, Ghidra exports (`.gzf`) of the Windows DLLs, DLL survey |
| `rev/FINDINGS.md` | running log of protocol findings (newest first) |
| `rev/proto.txt`, `rev/rev.txt` | high-level protocol and raw low-level notes |
| `rev/notes/usb-id-survey.md` | which USB IDs map to which Windows driver builds |
| `rev/notes/result-codes.md` | `VCS_RESULT_*` names and status-word mapping |
| `AGENTS.md` | upstream rules (Windows driver is the specification, evidence format) |

### Device IDs in the driver

`libfprint/syna_tudor_moc/syna_tudor_moc.c:47` has the `id_table`:
`00C9`, `00E7`, `00FF` enabled; `00D1`, `0124`, `0169` commented out.
**`00D4` is not present in any form.**

The README lists `00BE`, `00F3`, `00C9`, `00E7`, `00FF` as tested and says
untested UWP-WBDI IDs can be added as a VID/PID pair. The USB-ID survey
(`rev/notes/usb-id-survey.md`) has no `00D4` row either: none of the Windows
driver packages it surveyed listed that PID.

### Why it is still the best reference

- It targets match-in-sensor Synaptics Tudor hardware, which matches the
  endpoint layout of `06cb:00d4` (bulk OUT/IN + interrupt IN).
- It documents the exact USB framing, TLS dialect, pairing container and
  command set (`rev/proto.txt`, `rev/FINDINGS.md`).
- Its Windows baseline is the `synaWudfBioUsb*.dll` family, the same family the
  Dynabook driver belongs to (`Synaptics UWP WBDI`).

### Caveats

- Firmware and sensor keys are checked exactly (`10.1` today); a newer Dynabook
  sensor may run `10.2` / `10.10`, which this driver rejects.
- The match-in-sensor protocol is per SKU, so a shared Windows DLL line is not
  proof that `00D4` speaks the same protocol.
- Its own pairing data handling cannot read Windows' DPAPI-wrapped pairing data.
