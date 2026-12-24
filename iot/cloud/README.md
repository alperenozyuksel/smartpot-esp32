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

## Pair a phone or change networks

1. Use the standalone Worker and a commissioned board with QR v2 firmware. Firmware build 14 requires an update. Keep NVS intact when updating. Print the exact contents of the private WiFi-owner.txt file as an offline QR code, without the trailing newline. Keep this label on a concealed side of the enclosure. Do not send it to an online generator or include it in a release.
2. In SmartPot 1.7, tap **Bluetooth** or **Connect** and choose a nearby SmartPot. Allow system Bluetooth pairing, grant camera access and scan the label in the app. The ESP32 and phone verify separate HMAC proofs over fresh nonces on the encrypted BLE link. The app stores the label in secure storage after verification and repeats authentication automatically on subsequent connections. BOOT does not participate in setup and still controls manual watering.
3. Open **Wi-Fi and internet setup**. Enter a 2.4 GHz personal network with internet access, DNS and network time. Captive portals and enterprise login are unsupported. The ESP32 decrypts the credentials using AES-256-GCM and tries the new network for up to 18 seconds. It restores the previous settings on association failure.
4. After joining, the ESP32 sends a random phone ID with an authenticated reading. Cloudflare returns a phone-specific signing key over HTTPS. The firmware passes it to the approved BLE connection and clears the session on disconnect, cancellation or timeout. The phone checks a signed fresh reading before saving access in secure storage. A Wi-Fi connection alone does not grant remote access.
5. The app opens Internet automatically, including after a restart. It remembers one pot per phone. To change networks select Bluetooth again. Forgetting a pot only deletes that phone’s stored copy. To invalidate all phone keys after losing a phone, rotate DEVICE_TOKEN in the Worker and provision the ESP32 again. SP3 invitations use the independent APP_KEY and remain session-only on guest phones.

The label grants access to the pump. Keep it private. Forgetting a pot removes local credentials only. Replace the setup key through USB provisioning and reprint the label if it leaks. Earlier mobile builds cannot pair with QR v2 firmware over Bluetooth. Existing signed internet access remains available.

## Operation

The board posts about every four seconds. Readings expire after 11 seconds. A pump request expires after 5.5 seconds and is delivered at most once on a matching device session. Wait for reported pump state. The local ten-second cutoff remains active. The Worker keeps live state in memory and starts empty after a restart.

Keep the private files and physical board secure. The device holds credentials in NVS. To revoke an invitation, replace only APP_KEY in secrets.json with a fresh 32-byte random value encoded as 64 lowercase hex digits, redeploy with the updated file and repeat the --host command. A new owner key or device token requires repeating USB provisioning.

Review [Workers limits](https://developers.cloudflare.com/workers/platform/limits/) and [Durable Objects pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/). The free plan has daily limits. Close remote sessions when idle. Bluetooth and the physical button work independently of the cloud.
