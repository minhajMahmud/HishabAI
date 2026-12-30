# Google Drive backup

The shop's database stays the only source of truth. Google Drive holds encrypted copies of it. A restore puts the missing records back.

## What leaves the LAN

Only encrypted backup files, sent from the server to the owner's own Google Drive over HTTPS. Google cannot read them; neither can anyone without the backup password.

- The phone or browser never sees the Google client secret, a Google token or the backup key.
- The app asks only for `drive.file`. It sees the files it made and nothing else in the Drive. Files are never shared or made public.
- Password hashes, login sessions and reset codes are never backed up.

## How it works

1. **Connect.** The owner taps *Connect Google account*. Google's consent screen opens (OAuth 2.0 web flow with PKCE). Google sends the browser back to `/api/v1/backup/google/callback`, and the server keeps the refresh token encrypted.
2. **Backup password.** The owner sets it once (at least 8 characters). The backup key is derived from it with scrypt and a random salt. The salt and a key check travel with each backup; neither reveals the key. The server keeps a copy of the key encrypted with `BACKUP_SECRET`, so scheduled backups run without the password.
3. **Backup.** Every record of the shop is read in one transaction. The first backup, and one at least every 7 days, is *full*. The others are *incremental*: only records that changed, plus tombstones for records that are gone. The package is gzipped, encrypted with AES-256-GCM (bound to the shop and backup id) and uploaded in resumable 8 MiB chunks. Drive's size and MD5 are compared with ours. Only then is the run marked `succeeded`. A run with nothing new is `skipped`, and no file is written.
4. **Schedule.** A background thread in the API server checks every `BACKUP_SCHEDULER_INTERVAL_SECONDS`. It queues due backups (daily, weekly or monthly) and retries network failures up to 3 times. A run cut off by a restart is retried after 15 minutes. Only one backup per shop runs at a time.
5. **Restore.** The owner picks a backup and types the password. The server downloads the backup and every part it builds on, checks the SHA-256 and the key, and shows a preview. Nothing is written yet. On confirm it adds the missing records in one transaction. A record that exists with different content stops the whole restore (ERR-BAK-013). In an empty shop, stock and balances are recomputed and must equal the backup's, or nothing is saved (ERR-BAK-014).

Drive layout: `HishabAI_Backups/<shop name> (<shop id>)/<time>_<full|incremental>_<id>.hbk`, plus a `.json` manifest (counts, checksums, versions) next to each.

## Warning: the backup password

**If the owner forgets the backup password, the backups cannot be opened by anyone, including us.** Tell owners to write it down and keep it somewhere safe. Changing the password starts a new full backup. Older backups still need the old password.

## Google Cloud Console setup

1. Open <https://console.cloud.google.com/> and create a project (for example "HishabAI Backup").
2. **APIs & Services → Library**: enable **Google Drive API**.
3. **APIs & Services → OAuth consent screen**:
   - User type **External**. Fill in the app name, support email and developer email.
   - Scopes: add `openid`, `.../auth/userinfo.email` and `.../auth/drive.file`. All three are non-sensitive, so Google does not require a review.
   - While the app is in *Testing*, add each owner's Gmail under **Test users**. Refresh tokens of apps in *Testing* expire after 7 days. Choose **Publish app** for real use.
4. **APIs & Services → Credentials → Create credentials → OAuth client ID**:
   - Application type: **Web application**.
   - Authorized redirect URI: exactly the value of `GOOGLE_REDIRECT_URI` (see below).
5. Copy the client ID and client secret into `backend/.env` on the server. Never put them in the Flutter app or in git.

### The redirect URI

Google accepts only `https://` redirect URIs, or `http://localhost`. A LAN address such as `http://192.168.1.9:8000` is refused. Options:

- **HTTPS domain** (recommended): put the server behind a reverse proxy with a certificate, and use `https://shop.example.com/api/v1/backup/google/callback`.
- **Connect from the server PC**: set `GOOGLE_REDIRECT_URI=http://localhost:8000/api/v1/backup/google/callback`. Then press *Connect* in the app opened on the server PC itself. Phones on the LAN can still use backup and restore afterwards. Only the one-time connect needs the server PC.

Do not open a public tunnel to the server just for this.

## Environment variables

| Variable | Default | Meaning |
|---|---|---|
| `GOOGLE_CLIENT_ID` | empty | OAuth client ID. Empty keeps the feature off (ERR-BAK-001). |
| `GOOGLE_CLIENT_SECRET` | empty | OAuth client secret. Server only. |
| `GOOGLE_REDIRECT_URI` | empty | Must match the Console entry exactly. |
| `BACKUP_SECRET` | from `JWT_SECRET` | Encrypts stored Google tokens and backup keys. If it (or `JWT_SECRET`, when this is empty) changes, owners must connect Google again and re-enter the backup password. Backups in Drive stay readable with the password. |
| `BACKUP_SCHEDULER_ENABLED` | `true` | Run scheduled backups in the API process. |
| `BACKUP_SCHEDULER_INTERVAL_SECONDS` | `300` | How often the scheduler checks. |

## Deployment notes

- Run **one** API process with the scheduler enabled. With several workers (`uvicorn --workers N`, several containers), set `BACKUP_SCHEDULER_ENABLED=false` on all but one. Runs are claimed atomically, so a second scheduler cannot back up twice, but it does waste work.
- Migration `0014_google_drive_backup` adds `backup_connections`, `backup_runs` and `backup_record_states`. Back up the database before you run `alembic upgrade head`.
- Disconnecting revokes Google access and stops scheduled backups. The files stay in the owner's Drive.
- If the owner revokes access in their Google account, the next backup fails. The status shows *revoked*, a `backup_failed` notification appears, and the owner connects again.
- Invoice images are included in the backup and written back under `UPLOAD_DIR` on restore.

## Restoring on a new server

Install HishabAI, register the owner and create an empty shop. Connect the same Google account, open *Restore*, pick the newest backup and enter the backup password. Workers come back as inactive accounts without a password; the owner re-activates them, and each sets a new password.

Restoring another shop's backup into a shop on the **same** server is refused, because every record id is already used there.

## Tests

`backend/app/tests/test_backup.py` runs the whole flow against an in-memory fake of Google's OAuth and Drive endpoints. It covers connect, full, incremental, skipped and tombstone backups, encryption, a corrupted file, a wrong password, network retry, a cut-off run, revoked access, the schedule, tenant isolation, and restore on a new server. No real Google account is used, so one manual check with a real OAuth client is still needed before production.
