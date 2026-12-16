# Owner-approved ESP32 updates

This channel targets SmartPot NodeMCU-32S boards (ESP32, 4 MB, min_spiffs) provisioned for the [cloud service](../../iot/cloud/README.md). The owner releases one build to all compatible devices. The app invitation and Wi-Fi setup code cannot publish firmware.

## Commission a board

1. Disconnect pump power, back up the full flash and export any files in SPIFFS. The previous huge_app layout has one application slot. A one-time wired migration is required. The new layout preserves NVS at 0x9000, uses two 1,966,080-byte slots and reduces SPIFFS to 128 KiB.
2. Use a verified main branch candidate. Flash its matching bootloader at 0x1000, partition table at 0x8000, 8 KiB boot_app0 at 0xe000 and application at 0x10000 over USB. Do not flash the merged image over existing NVS. Keep the backup private. Provision the Cloudflare host over USB if needed.
3. Check the serial output at 115200 baud for the build number and HTTPS 204. Test with motor power disconnected before using a pump. Validate first on a bench unit, including an interrupted download and a deliberately failed boot, before rolling out to multiple physical devices.

## Prepare and approve

The CI workflow assigns its increasing run number as the firmware build. Keep the workflow identity stable. Only a successful main push at the current commit can be released. The owner tool checks the four product jobs and the ota-candidate job, verifies the GitHub artifact digest, inspects the flash map and embedded build number, then shows the application SHA-256. CI has no signing key.

Use Windows, Python 3.10+, Node 22+, authenticated GitHub CLI and Cloudflare Wrangler 4. Set SMARTPOT_GH and SMARTPOT_WRANGLER for nonstandard CLI paths. The first command only checks the candidate. The second asks for an exact approval phrase before signing and deploying.

```sh
python firmware/ota/release.py RUN_ID
python firmware/ota/release.py RUN_ID --publish ../pot-private
```

For independent installations, replace the checked-in public key before the first build. Move the old OtaKey.h aside and run `node firmware/ota/key.mjs ../pot-private/ota.dpapi` from the repository root. The release key is protected by Windows DPAPI under the current user. Protect that profile and maintain a tested recovery plan. Losing access without a signed key transition requires USB recommissioning. Use a dedicated signing account or hardware key for production fleets. Keep this workspace trusted.

The publisher uses the reserved Worker name smartpot-ota on the same workers.dev account as the device host. It deploys only a signed 112-byte stable.bin and the matching numbered application file. Never use that Worker for unrelated content. The public files contain no device tokens.

## Device behavior

After provisioning, the board checks over HTTPS after 60–90 seconds and approximately every 30–32 minutes. It validates the SP32-AB1 model, increasing build, application size and P-256 signature over the header and SHA-256. The pump task must acknowledge a stopped motor before writing the inactive slot. Watering is unavailable during transfer. A failed transfer leaves the active slot in place.

On a trial boot, the pump stays disabled until BLE, storage, the telemetry task and four sampling cycles are ready. A reset before confirmation triggers bootloader rollback. A 60-second timer requests a reset if initialization stalls. A failed build is skipped until a higher build is released. An offline router or missing individual sensor does not by itself fail the trial. The device enforces these checks in application software. Hardware Secure Boot, flash encryption, per-device rollout groups and hardware anti-rollback are outside this implementation.
