# Portable SmartPot

One ESP32 sends its latest measurements to a Cloudflare Worker. One Durable Object coordinates signed app requests and short-lived pump commands. A computer is needed for initial commissioning only.

## Set up your own pot

Use Python 3.10+, pyserial, Node.js and Wrangler 4. Sign in to Cloudflare, enable a workers.dev subdomain and run these commands from the repository root. Pick a private directory outside Git. Replace the example host with the exact workers.dev name printed by Wrangler.

```sh
python -m pip install pyserial
npx wrangler@4 login
python iot/cloud/setup.py ../pot-private
npx wrangler@4 deploy --config iot/cloud/wrangler.jsonc --secrets-file ../pot-private/secrets.json --no-autoconfig
python iot/cloud/setup.py ../pot-private --host smartpot-esp32.example.workers.dev
```

Disconnect pump power during commissioning. Use the [OTA migration guide](../../firmware/ota/README.md) for the 4 MB NodeMCU-32S min_spiffs layout. Preserve NVS on existing installations. Release BOOT and start the board normally. Close any serial monitor and substitute the actual port below.

```sh
python iot/cloud/setup.py ../pot-private --port COM5
```

The USB step writes the host, device token and Wi-Fi setup key. The existing home Wi-Fi and soil calibration stay in place. A successful upload prints `IoT HTTPS 204` at 115200 baud.

## Change networks

1. Connect over Bluetooth with the 1.5 app. Allow pairing when prompted.
2. Open Settings → Wi-Fi setup. Paste the content of `WiFi-owner.txt` (SPW1), the SSID and password. Use a 2.4 GHz personal network with internet, DNS and network time. Captive portals and enterprise login are unsupported.
3. The app encrypts the credentials with AES-256-GCM and a fresh device nonce. The ESP32 tries the new network for up to 18 seconds. It saves the new network only after Wi-Fi association succeeds. A failed attempt restores the previous settings. Wi-Fi success alone does not confirm internet access.
4. Select Internet and enter the entire `SmartPot-invite.txt` (SP3). Check for fresh readings. Anyone with that invitation may start or stop the pump. Keep automatic time enabled.

## Operation

The board posts about every four seconds. Readings expire after 11 seconds. A pump request expires after 5.5 seconds and is delivered at most once on a matching device session. Wait for reported pump state. The local ten-second cutoff remains active. The Worker keeps live state in memory and starts empty after a restart.

Keep the private files and physical board secure. The device holds credentials in NVS. To revoke an invitation, replace only APP_KEY in secrets.json with a fresh 32-byte random value encoded as 64 lowercase hex digits, redeploy with the updated file and repeat the --host command. A new owner key or device token requires repeating USB provisioning.

Review [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) and [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/). The free plan has daily limits. Close remote sessions when idle. Bluetooth and the physical button work independently of the cloud.
