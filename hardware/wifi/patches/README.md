# Local patches

- [replenish-rx-buffers.patch](replenish-rx-buffers.patch) replenishes
  reaped ath12k descriptors and releases incomplete buffers after receiving
  no complete packet. [The Wi-Fi module](../default.nix)
  applies the experimental backport via `boot.kernelPatches` to held Linux
  7.3.7. Provenance is `efb2d11` and the
  [kernel submission](https://lists.openwall.net/linux-kernel/2026/10/16/1632).
  Remove once the selected kernel has an equivalent fix or a controlled trial
  shows no benefit for WCN7850 stalls. Keep a working
  boot fallback and verify Wi-Fi after a coordinated reboot. See the
  [Wi-Fi guide](../README.md#experimental-receive-buffer-backport).
