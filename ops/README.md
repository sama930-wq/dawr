# Linux operations starter

These files are deployment templates for an Ubuntu server. They do not claim a server has been provisioned.

## Build the C++ simulator
```bash
sudo apt-get update
sudo apt-get install -y build-essential cmake
cmake -S cpp -B cpp/build -DCMAKE_BUILD_TYPE=Release
cmake --build cpp/build --parallel
ctest --test-dir cpp/build --output-on-failure
./cpp/build/dawr-sim --customers 200 --counters 4 --service-minutes 4
```

## Run the Next.js app with systemd
Create a dedicated `dawr` Linux user, deploy the repository to `/opt/dawr`, run `npm ci` (or `npm install` when no lockfile exists) and `npm run build`. Store production environment variables in `/etc/dawr/dawr.env` with mode 0600. Copy `systemd/dawr.service` to `/etc/systemd/system/dawr.service`, then run `systemctl daemon-reload`, `systemctl enable --now dawr`, and `systemctl status dawr`.

Install `logrotate/dawr` into `/etc/logrotate.d/dawr`. Configure a reverse proxy with TLS and expose only the proxy publicly. Do not expose the Node process directly.

## Health and backups
The health check expects `GET /api/health` to return HTTP 2xx. The backup script requires PostgreSQL client tools and a protected `DATABASE_URL`. Test restore into a separate database before treating backups as valid. Never commit secrets or backup files.
