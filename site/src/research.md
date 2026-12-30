# Research notes

Everything below this point is the working record: reverse-engineering,
protocol analysis, experiments with raw results, and the decisions
taken with their evidence. The user-facing pages are
[Home](index.html) / [Install](install.html) / [Daily use](use.html) /
[How it works](how.html); this page only routes to the detailed
documents in the repo's [`docs/`](https://github.com/brrrassica/dynabook-x40j-fprintd/tree/main/docs)
directory.

## Start here

| Document | Contents |
|---|---|
| [experiment-log.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/experiment-log.md) | The full chronological log: every probe, capture, experiment and result on the real hardware, newest last. **The primary source.** |
| [hardware.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/hardware.md) | USB descriptors, sysfs, SecurePad details, how to re-read the captures |
| [support-status.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/support-status.md) | What upstream libfprint / community projects say about `06cb:00d4` |

## Route and decision history

| Document | Contents |
|---|---|
| [driver-options.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/driver-options.md) | Every driver route considered, with effort/risk ratings |
| [driver-development-plan.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/driver-development-plan.md) | The phased plan that was followed |
| [vendor-driver.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/vendor-driver.md) | The vendor Windows driver as specification (proprietary files never committed) |
| [reference-inventory.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/reference-inventory.md) | What the `synaTudorMiS` reference checkout contains and why it was chosen |

## Stack integration

| Document | Contents |
|---|---|
| [fprintd-and-pam.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/fprintd-and-pam.md) | fprintd + PAM internals, Omarchy specifics, debugging |
| [integration-vpasskey.md](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/docs/integration-vpasskey.md) | Compatibility analysis with the vpasskey-btw passkey project |

## The tools

`tools/fp-probe.c` is a standalone read-only libusb probe for the sensor:
`GET_VERSION`, `GET_START_INFO`, `HW_INFO_GET`, storage-partition read,
and a restore-feasibility test mode. `scripts/` has the hardware
re-capture, fprintd state inspection, PAM apply/remove and vpasskey
readiness scripts. See the repo tree:
[`tools/`](https://github.com/brrrassica/dynabook-x40j-fprintd/tree/main/tools) ·
[`scripts/`](https://github.com/brrrassica/dynabook-x40j-fprintd/tree/main/scripts) ·
[`captures/`](https://github.com/brrrassica/dynabook-x40j-fprintd/tree/main/captures).

Binary captures containing pairing data (`captures/*.bin`, the
`reference/` clones) are gitignored and never published.

## Upstream

- Working driver patch for this ID:
  [`patches/0001-synatlsmoc-add-06cb-00d4.patch`](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/patches/0001-synatlsmoc-add-06cb-00d4.patch)
- Tracking issue for this sensor upstream:
  [Popax21/synaTudor#53](https://github.com/Popax21/synaTudor/issues/53)

## License

[MIT](https://github.com/brrrassica/dynabook-x40j-fprintd/blob/main/LICENSE)
for this repo's patches, scripts, tools and docs. Upstream bases keep
their own licenses (libfprint/fprintd: LGPL; synaTudorMiS: MIT). No
vendor binaries are committed or executed.
