# LAN Connection: Run HishabAI on One PC, Use It from Phones

One Ubuntu PC (the **host**) runs HishabAI. Phones and laptops on the **same Wi-Fi** open it in their browser.
They do not need to install an app, Flutter or Android Studio.

```text
            Ubuntu host PC  (backend + web app, one address)
                   │
             Wi-Fi / LAN
        ┌──────────┼──────────┐
     Phone 1    Phone 2    Laptop     (browser: http://<HOST-IP>:8000)
```

> **Security:** this setup is for a trusted private network (home or shop Wi-Fi) only.
> Do not open it to the internet. Do not disable the firewall.

---

## 1. Requirements (host PC)

| Need | Check with |
|---|---|
| Ubuntu with Wi-Fi or Ethernet on the same network as the phones | `ip -4 addr` |
| Python 3 | `python3 --version` |
| Flutter SDK (to build the web app) | `flutter --version` |
| `openssl` (only for HTTPS mode) | `openssl version` |
| This repository | `cd HishabAI` |

---

## 2. One-time setup (host PC)

Run these commands in order from the repository folder.

1. Create the backend environment, settings file and database:

   ```bash
   python3 run.py --local
   ```

   Wait until you see `Uvicorn running`, then press `Ctrl+C`.
   This creates `backend/.venv`, `backend/.env` and runs the database migrations.

2. Make the start script executable (only needed once):

   ```bash
   chmod +x scripts/start-lan.sh
   ```

3. Allow phones through the firewall, for your local network only.
   The start script prints the exact line with your subnet and port. Example:

   ```bash
   sudo ufw allow from 192.168.1.0/24 to any port 8000 proto tcp
   ```

---

## 3. Start the server (host PC)

```bash
./scripts/start-lan.sh
```

The script:

1. checks that the backend environment, `.env` and Flutter are present;
2. finds the PC's LAN IP address;
3. checks that the port is free;
4. builds the Flutter web app if the code changed since the last build;
5. runs database migrations (never deletes data);
6. starts the server on `0.0.0.0` and prints the addresses.

Example output:

```text
  HishabAI is starting.
  On this PC:            http://localhost:8000
  On phones (same Wi-Fi): http://192.168.1.28:8000
  If phones cannot connect and ufw is active, allow only your LAN on this port:
    sudo ufw allow from 192.168.1.0/24 to any port 8000 proto tcp
  Stop: Ctrl+C
```

Keep this terminal open while people use the app.

### Options

| Command | What it does |
|---|---|
| `./scripts/start-lan.sh` | Normal start over HTTP on port 8000 |
| `./scripts/start-lan.sh --https` | HTTPS with a self-signed certificate. **Needed for voice recording on phones.** |
| `./scripts/start-lan.sh --rebuild` | Force a fresh build of the web app |
| `PORT=9000 ./scripts/start-lan.sh` | Use another port (then allow that port in the firewall) |

### Stop

Press `Ctrl+C` in the terminal where the server runs.

---

## 4. Connect from a phone

1. Connect the phone to the **same Wi-Fi** as the host PC.
2. Open Chrome (or any browser).
3. Type the address the script printed, for example `http://192.168.1.28:8000`.
4. Register a new account or log in.
5. Optional: browser menu > **Add to Home screen**, so it opens like an app.

With `--https`, the browser first shows a certificate warning, because the certificate is self-signed.
Tap **Advanced** > **Proceed to 192.168.1.28**. This is expected on your own LAN.

---

## 5. What works on phones

| Feature | Plain HTTP | HTTPS (`--https`) |
|---|---|---|
| Login, register, logout | Yes | Yes |
| Sales, purchases, customers, stock, reports | Yes | Yes |
| Invoice photo (camera or gallery) and PDF upload | Yes | Yes |
| Voice entry (microphone) | **No**: browsers allow the microphone only over HTTPS | Yes |

Several people can use the app at the same time. Each person logs in with their own account and sees only their own
shop's data; the server checks permissions on every request.

Each browser also keeps its own local copy of its shop data and syncs it to the host PC.

---

## 6. How it works (for maintainers)

- The backend (FastAPI) serves both the API (`/api/v1/...`) and the Flutter web build from the same address.
  It does this only when `WEB_DIR` is set, which the start script does.
- The web app is built with `--dart-define=API_BASE_URL=/`, meaning "call the server this page came from".
  No IP address is baked into the build, so a changed IP needs no rebuild. No CORS setup is needed.
- `/docs` (the API explorer) is switched off in this mode.
- Secrets stay in `backend/.env` on the host. The web build contains no secrets.
- In `docker-compose.yml`, PostgreSQL and Ollama listen on `127.0.0.1` only, so phones cannot reach them.
  If those containers already ran with the old settings, recreate them once:
  `sudo docker compose up -d db ollama`.
- The HTTPS certificate is stored in `backend/.lan-cert/` (not committed to git).
  It is made again automatically when the PC's IP changes.

---

## 7. Troubleshooting

| Problem | Fix |
|---|---|
| `ERROR: port 8000 is already in use` | Stop the program the message shows, or run `PORT=9000 ./scripts/start-lan.sh` |
| `backend virtualenv missing` or `backend/.env missing` | Run `python3 run.py --local` once, then `Ctrl+C` |
| `flutter not in PATH` | Install Flutter, or add it to `PATH` |
| `no LAN IPv4 address found` | Connect the PC to Wi-Fi or Ethernet |
| Works on the PC but not on the phone | 1. Is the phone on the same Wi-Fi? Guest networks often block devices from each other. 2. Run the `sudo ufw allow ...` line. 3. Use the IP the script printed. |
| Phone shows an old version of the app | Run `./scripts/start-lan.sh --rebuild`, then reload the page on the phone |
| Voice button shows an error on the phone | Start with `./scripts/start-lan.sh --https` and open the `https://` address |
| The PC's IP changed | Restart the script and use the new address it prints |

### Useful checks on the host PC

```bash
ip -4 route get 1.1.1.1                       # shows the LAN IP after "src"
ss -ltnp | grep :8000                         # is the server listening?
curl -s http://localhost:8000/health          # should print {"status":"ok"}
sudo ufw status                               # firewall rules
```

---

## 8. Not for the internet

For use outside your own network you need a real domain, a proper TLS certificate, `APP_ENV=production`,
a strong `JWT_SECRET`, and a production deployment.
Do not use this LAN setup with public tunnels or port forwarding.
