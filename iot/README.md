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

The device sends the existing 20-byte BLE frame plus a pump output byte via authenticated HTTPS every 10 seconds. The newest sample replaces older samples. [Dashboard](http://127.0.0.1:8088/) and `/v1/latest` expose only the last sample in memory, cleared on restart. After 35 seconds the page marks the sample stale. No remote watering endpoint exists. The desktop must be running. This NodePort configuration is for local kind only. Keep the dashboard port off the LAN.

## CI and delivery

Push to main or open a pull request for Flutter checks, a test APK, firmware tests and binaries, API tests and a disposable Kubernetes rollout. Artifact APKs use a runner development key and may not upgrade an existing install. A matching `vX.Y.Z` tag publishes the tested service version to GHCR after all jobs succeed. No runner receives access to the local cluster. To update the local image, rebuild and load it as above, then run `kubectl -n smartpot rollout restart deployment/smartpot`. No action flashes a physical device.
