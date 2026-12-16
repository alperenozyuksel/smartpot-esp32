# Local SmartPot telemetry

Use Docker Desktop in Linux container mode, kind, kubectl, Python 3 with Tk and pyserial, and OpenSSL. Run from the repository root. Reserve the computer's LAN IPv4 address in DHCP. The ESP32 must be able to reach the computer on TCP 8443 and resolve NTP servers. Use a 2.4 GHz network with a password.

## Set up the cluster

Choose a new private folder outside the checkout. Do not publish your private keys, token, kubeconfig, or provisioned flash dump.

```powershell
$private = Join-Path $HOME 'smartpot-private'
New-Item -ItemType Directory -Path $private
$ip = Read-Host 'Computer LAN IPv4'
$env:KUBECONFIG = Join-Path $private 'smartpot.kubeconfig'
(Get-Content iot/kind.yaml -Raw).Replace('LAN_IP',$ip) | Set-Content "$private/kind.yaml" -Encoding ascii
kind create cluster --name smartpot --config "$private/kind.yaml" --kubeconfig $env:KUBECONFIG
python iot/keys.py $ip "$private/iot-secrets"
docker build -t smartpot:local iot
kind load docker-image smartpot:local --name smartpot
kubectl create namespace smartpot
kubectl -n smartpot create secret generic smartpot-device --from-file="$private/iot-secrets/tls.crt" --from-file="$private/iot-secrets/tls.key" --from-file="$private/iot-secrets/token"
kubectl -n smartpot apply -f iot/kubernetes.yaml
kubectl -n smartpot rollout status deployment/smartpot
```

## Enable direct Wi-Fi

Use the exact firmware build flags in the [workflow](../.github/workflows/smartpot.yml). This image needs the 4 MB huge_app partition map. When migrating from the default map, back up the device first, including any files. The OTA slot and filesystem layout change. Keep motor power off. Flash the matching bootloader, partition table, boot_app0 and app via USB. The NVS offset is unchanged.

Close serial monitors. Run `python iot/provision.py COM5 "$private/iot-secrets"` with your board's port. Wi-Fi credentials, endpoint, token and CA are stored in device NVS, which is unencrypted by default. No passwords are required to build. Provision again if the network, endpoint or keys change.

The device sends the 20-byte BLE frame plus a pump output byte via authenticated HTTPS about every two seconds. The [sensor dashboard](http://127.0.0.1:8088/) and `/v1/latest` show the latest sample in memory. Restarting the service clears the sample and any pending command. This single-device configuration is for local kind only. Keep ports 8088 and 8767 on loopback.

## PC monitoring and manual watering

From the repository root, use the same private folder as above and Python 3.11 or later.

```powershell
flutter pub get
flutter build web --release --dart-define=SMARTPOT_PC=true --no-wasm-dry-run --no-web-resources-cdn
python iot/pc.py "$private/iot-secrets"
```

Open [SmartPot on this PC](http://127.0.0.1:8767/). Keep the bridge running and use it only on a trusted PC. Other local users and programs can operate the bridge. It checks the browser origin and keeps the derived controller credential outside the browser. Android and iPhone builds continue to use BLE.

**Water** and **Stop** use the next authenticated ESP32 upload to deliver a single command. A pending command expires after 3.5 seconds. A reboot or a pump state change invalidates pending starts. The app waits for the reported output and disables control for readings older than six seconds. Delivery and acknowledgement can take several seconds. Closing the tab or losing Wi-Fi does not stop an active pump. Press BOOT for a local stop. Firmware limits each run to 10 seconds. Keep the pump in view while testing.

## Remote access

Requires the running SmartPot kind cluster above, Docker Compose and Python 3.11+. Use the existing private directory containing the provisioned device token. The bridge reads the controller credential from a separate local file. The ESP32 keeps using the local service. No firmware change is needed after 1.3.0.

```powershell
python iot/remote.py "$private/iot-secrets" start
python iot/remote.py "$private/iot-secrets" invite
python iot/remote.py "$private/iot-secrets" rotate
python iot/remote.py "$private/iot-secrets" stop
```

Run one action at a time. The default tunnel is [Cloudflare Quick Tunnel](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/). To switch to the optional [localhost.run HTTPS tunnel](https://localhost.run/docs/http-tunnels/), add `--fallback` to start, invite and rotate. The SSH host key is pinned in `iot/tunnel/known_hosts`. The gateway binds only to the shared container loopback interface. No public host port is required.

Share **only** the contents of `SmartPot-invite.txt` privately. Anyone with the current code can view sensors and operate the pump. The address may change on restart. Use `invite` to retrieve the current code, `rotate` to replace the shared key for everyone, or `stop` to take the gateway down. Keep all key files out of Git. The tunnel provider terminates HTTPS and can see measurements. Requests and replies use HMAC-SHA256, a nonce and a time window. Keep clocks synchronized. Starts require a current session and are limited to one per 12 seconds. Check fresh telemetry and supervise watering. A lost connection cannot cancel an active run. BOOT and the firmware's ten-second cutoff remain active.

## CI and delivery

Push to main or open a pull request for Flutter checks, a test APK, firmware tests and binaries, API tests and a disposable Kubernetes rollout. Artifact APKs use a runner development key and may not upgrade an existing install. A matching `vX.Y.Z` tag publishes the tested service version to GHCR after all jobs succeed. No runner receives access to the local cluster. To update the local image, rebuild and load it as above, then run `kubectl -n smartpot rollout restart deployment/smartpot`. No action flashes a physical device.
