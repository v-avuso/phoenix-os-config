# Local patches

- [instawow-bounded-ranges.patch](instawow-bounded-ranges.patch)
  avoids full downloads when the GitHub assets API rejects suffix ranges,
  bounds add-on network work and preserves cancellation. [The WoW package
  override](../wow.nix) applies it to InstaWoW
  7.3.0. Provenance is `871b4d38`.
  [Upstream 7.3.1](https://github.com/layday/instawow/blob/v7.3.1/src/instawow/_sources/github.py#L168-L195)
  still uses suffix probes with an unrestricted fallback. Remove when the selected
  source passes the [native regression fixture](../tests/test_instawow_ranges.py)
  and a read-only update dry run against the affected release provider.
- [instawow-warn-only.patch](instawow-warn-only.patch) lets scheduled
  work warn and continue for explicitly optional add-ons while surfacing
  required add-on failures. [The same package override](../wow.nix)
  applies it. Provenance is `6835dfde`. Remove when supported per-package
  failure policy preserves these outcomes and retries optional packages on
  the next due run, or when that optional-package policy is deliberately retired.
