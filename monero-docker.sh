#!/bin/bash

set -e

# ==========================================
# CONFIGURATION LOADING
# ==========================================
INSTALL_DIR="/var/docker/scripts/monero"
ENV_FILE="$INSTALL_DIR/.env"

mkdir -p "$INSTALL_DIR"

DEFAULT_WALLET="1234EwxntPjbMmCK2nx1K1CanCNhkzjac1CN2AJiAFam479rEtTApW4C2YcGovLfPNQGCB8gcMEVyi8xM3EsqCQCZPBt11234"
DEFAULT_POOL="gulf.moneroocean.stream:10128"
DEFAULT_WORKER="debian-laptop"
DEFAULT_PORT="23472"

if [[ ! -f "$ENV_FILE" ]]; then
    echo "Creating default .env file at $ENV_FILE"
    cat > "$ENV_FILE" <<EOF
WALLET="$DEFAULT_WALLET"
POOL="$DEFAULT_POOL"
WORKER_NAME="$DEFAULT_WORKER"
DASHBOARD_PORT="$DEFAULT_PORT"
EOF
fi

source "$ENV_FILE"

WALLET=${WALLET:-$DEFAULT_WALLET}
POOL=${POOL:-$DEFAULT_POOL}
WORKER_NAME=${WORKER_NAME:-$DEFAULT_WORKER}
DASHBOARD_PORT=${DASHBOARD_PORT:-$DEFAULT_PORT}

# ==========================================
# FUNCTIONS
# ==========================================
check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo "Error: Please run this script with sudo."
        exit 1
    fi
}

install_docker() {
    if command -v docker &> /dev/null && docker compose version &> /dev/null; then return; fi
    echo "Installing Docker..."
    apt update && apt install -y ca-certificates curl gnupg
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
    apt update && apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    systemctl enable --now docker
}

generate_compose() {
    cat > docker-compose.yml <<EOF
services:
  xmrig:
    image: drumsergio/cashpilot-xmrig:6.27.0-r1
    container_name: xmrig
    restart: unless-stopped
    volumes:
      - /sys/class/thermal:/sys/class/thermal:ro
      - /sys/class/hwmon:/sys/class/hwmon:ro
      - xmrig_tmp:/tmp
    entrypoint: >
      /bin/sh -c "
      (while true; do
        TEMP=\$\$(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | head -n 1);
        if [ -n \"\$\$TEMP\" ]; then
          echo \$\$((TEMP / 1000)) > /tmp/cpu_temp;
        else
          TEMP2=\$\$(cat /sys/class/hwmon/hwmon*/temp*_input 2>/dev/null | head -n 1);
          if [ -n \"\$\$TEMP2\" ]; then echo \$\$((TEMP2 / 1000)) > /tmp/cpu_temp; fi
        fi;
        sleep 2;
      done) &
      exec /usr/local/bin/xmrig -o ${POOL} -u ${WALLET} -p ${WORKER_NAME} --http-host=0.0.0.0 --http-port=8080 --randomx-wrmsr=-1 --no-color
      "
    deploy:
      resources:
        limits:
          memory: 2800M
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"

  logtail:
    image: python:3.11-alpine
    container_name: monero-logtail
    restart: unless-stopped
    command: >
      sh -c "apk add --no-cache curl &&
      while true; do
        curl -s --unix-socket /var/run/docker.sock 'http://localhost/containers/xmrig/logs?stdout=1&stderr=1&tail=200' > /tmp/xmrig.log;
        sleep 2;
      done &
      python3 -m http.server 9000 --directory /tmp"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - xmrig_tmp:/tmp
    depends_on: [xmrig]

  dashboard:
    image: nginx:alpine
    container_name: monero-dashboard
    restart: unless-stopped
    ports:
      - "${DASHBOARD_PORT}:80"
    volumes:
      - ./nginx/default.conf:/etc/nginx/conf.d/default.conf:ro
      - ./nginx/index.html:/usr/share/nginx/html/index.html:ro
    depends_on: [xmrig, logtail]

volumes:
  xmrig_tmp:
EOF
}

do_install() {
    check_root
    install_docker

    echo "Setting up directories in $INSTALL_DIR..."
    mkdir -p "$INSTALL_DIR/nginx"
    cd "$INSTALL_DIR"

    rm -rf backend docker-compose.yml nginx/index.html nginx/default.conf
    generate_compose

    cat > nginx/default.conf <<'EOF'
server {
    listen 80;
    location / {
        root /usr/share/nginx/html;
        index index.html;
    }
    location /api/summary {
        proxy_pass http://xmrig:8080/1/summary;
        proxy_set_header Host $host;
    }
    location /api/logs {
        proxy_pass http://logtail:9000/xmrig.log;
        proxy_set_header Host $host;
    }
    location /api/temp {
        proxy_pass http://logtail:9000/cpu_temp;
        proxy_set_header Host $host;
    }
}
EOF

    cat > nginx/index.html <<'HTML'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>XMR Control Center</title>
    <script src="https://cdn.jsdelivr.net/npm/chart.js"></script>
    <style>
        :root {
            --bg-main: #0b1120; --bg-card: #151e31; --border: #1e293b;
            --text-main: #f8fafc; --text-muted: #94a3b8;
            --accent: #00e676; --danger: #ef4444;
        }
        * { box-sizing: border-box; margin: 0; padding: 0; font-family: 'Segoe UI', sans-serif; }
        body { background: var(--bg-main); color: var(--text-main); display: flex; height: 100vh; overflow: hidden; }

        .sidebar { width: 250px; border-right: 1px solid var(--border); padding: 20px; display: flex; flex-direction: column; }
        .logo { font-size: 1.5rem; font-weight: bold; margin-bottom: 40px; display: flex; align-items: center; gap: 10px; }
        .logo span { color: var(--accent); }
        .nav-item { padding: 12px 15px; margin-bottom: 5px; border-radius: 8px; color: var(--text-muted); display: flex; align-items: center; gap: 10px; cursor: pointer; transition: 0.2s; }
        .nav-item:hover { color: var(--text-main); background: rgba(255,255,255,0.05); }
        .nav-item.active { background: var(--bg-card); color: var(--text-main); border-left: 3px solid var(--accent); }

        .main-content { flex: 1; padding: 30px; overflow-y: auto; }
        .header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 30px; }
        .status-badge { background: rgba(0, 230, 118, 0.1); color: var(--accent); padding: 8px 16px; border-radius: 20px; font-size: 0.85rem; font-weight: bold; border: 1px solid var(--accent); display: flex; align-items: center; gap: 8px; }
        .status-dot { width: 8px; height: 8px; background: var(--accent); border-radius: 50%; animation: pulse 1.5s infinite; }

        .view { display: none; }
        .view.active { display: block; }

        .grid-stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: 20px; margin-bottom: 30px; }
        .card { background: var(--bg-card); border: 1px solid var(--border); border-radius: 12px; padding: 20px; }
        .card-title { color: var(--text-muted); font-size: 0.85rem; margin-bottom: 10px; text-transform: uppercase; }
        .card-value { font-size: 1.8rem; font-weight: bold; }

        .chart-container { background: var(--bg-card); border: 1px solid var(--border); border-radius: 12px; padding: 20px; height: 400px; display: flex; flex-direction: column; }
        canvas { flex: 1; max-height: 320px; }

        .log-container { background: #000; border: 1px solid var(--border); border-radius: 12px; padding: 20px; height: calc(100vh - 150px); overflow-y: auto; }
        .log-container pre { font-family: 'Consolas', monospace; font-size: 0.8rem; color: #a3be8c; white-space: pre-wrap; line-height: 1.5; }
        @keyframes pulse { 0% { opacity: 1; } 50% { opacity: 0.5; } 100% { opacity: 1; } }
    </style>
</head>
<body>
    <div class="sidebar">
        <div class="logo"><span>⬢</span> XMR Control</div>
        <div class="nav-item active" onclick="switchView('dashboard', this)">Dashboard</div>
        <div class="nav-item" onclick="switchView('logs', this)">Live Logs</div>
    </div>

    <div class="main-content">
        <div class="header">
            <h1 id="page-title">Mining Dashboard</h1>
            <div class="status-badge"><div class="status-dot"></div> MINING ACTIVE</div>
        </div>

        <div id="view-dashboard" class="view active">
            <div class="grid-stats">
                <div class="card">
                    <div class="card-title">Current Hashrate</div>
                    <div class="card-value" id="hashrate">Waiting...</div>
                </div>
                <div class="card">
                    <div class="card-title">Accepted Shares</div>
                    <div class="card-value" id="accepted">0</div>
                </div>
                <div class="card">
                    <div class="card-title">Rejected Shares</div>
                    <div class="card-value" id="rejected" style="color:var(--danger);">0</div>
                </div>
                <div class="card">
                    <div class="card-title">CPU Temperature</div>
                    <div class="card-value" id="temp">Loading...</div>
                </div>
            </div>
            <div class="chart-container">
                <h3 style="margin-bottom: 20px; font-weight: 500;">Performance History</h3>
                <canvas id="hashrateChart"></canvas>
            </div>
        </div>

        <div id="view-logs" class="view">
            <div class="log-container">
                <pre id="log-output">Loading logs...</pre>
            </div>
        </div>
    </div>

    <script>
        function switchView(viewName, element) {
            document.querySelectorAll('.view').forEach(el => el.classList.remove('active'));
            document.querySelectorAll('.nav-item').forEach(el => el.classList.remove('active'));
            document.getElementById('view-' + viewName).classList.add('active');
            element.classList.add('active');
            document.getElementById('page-title').innerText = viewName === 'dashboard' ? 'Mining Dashboard' : 'Live Logs';
            if (viewName === 'logs') fetchLogs();
        }

        const ctx = document.getElementById('hashrateChart').getContext('2d');
        const gradient = ctx.createLinearGradient(0, 0, 0, 400);
        gradient.addColorStop(0, 'rgba(0, 230, 118, 0.4)');
        gradient.addColorStop(1, 'rgba(0, 230, 118, 0.0)');

        const chart = new Chart(ctx, {
            type: 'line',
            data: { labels: Array(30).fill(''), datasets: [{ data: Array(30).fill(0), borderColor: '#00e676', backgroundColor: gradient, borderWidth: 2, fill: true, pointRadius: 0, tension: 0.4 }] },
            options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } }, scales: { x: { display: false }, y: { grid: { color: '#1e293b' }, ticks: { color: '#94a3b8' }, beginAtZero: true } }, animation: { duration: 0 } }
        });

        function formatHash(h) { return h > 1e6 ? (h/1e6).toFixed(2)+' MH/s' : h > 1e3 ? (h/1e3).toFixed(2)+' kH/s' : h+' H/s'; }

        setInterval(async () => {
            try {
                const response = await fetch('/api/summary');
                const data = await response.json();

                const currentHash = data.hashrate.total[0] || 0;
                document.getElementById('hashrate').innerText = formatHash(currentHash);
                document.getElementById('accepted').innerText = data.results.shares_good || 0;
                document.getElementById('rejected').innerText = data.results.shares_total - (data.results.shares_good || 0) || 0;

                chart.data.datasets[0].data.shift();
                chart.data.datasets[0].data.push(currentHash);
                chart.update();
            } catch (error) {
                console.error("Waiting for API...", error);
            }
        }, 5000);

        setInterval(async () => {
            try {
                const res = await fetch('/api/temp');
                const tempText = await res.text();
                if (tempText && !isNaN(tempText)) {
                    document.getElementById('temp').innerText = tempText.trim() + ' °C';
                }
            } catch(e) {
                // Ignore temp errors
            }
        }, 5000);

        let logInterval;
        async function fetchLogs() {
            if (logInterval) clearInterval(logInterval);
            logInterval = setInterval(async () => {
                try {
                    const res = await fetch('/api/logs');
                    const text = await res.text();
                    const logBox = document.getElementById('log-output');
                    const isScrolledToBottom = logBox.parentElement.scrollHeight - logBox.parentElement.scrollTop <= logBox.parentElement.clientHeight + 50;
                    logBox.innerText = text;
                    if (isScrolledToBottom) logBox.parentElement.scrollTop = logBox.parentElement.scrollHeight;
                } catch(e) { console.error(e); }
            }, 3000);
        }
    </script>
</body>
</html>
HTML

    cat > logs.sh <<'EOF'
#!/bin/bash
docker logs -f --tail 50 xmrig
EOF
    chmod +x logs.sh

    cat > uninstall.sh <<'EOF'
#!/bin/bash
cd "$(dirname "$0")"
docker compose down
read -p "Delete data and .env file? [y/N] " -n 1 -r; echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    cd /
    rm -rf "$(dirname "$0")"
    echo "Directory and .env deleted."
else
    echo "Containers stopped. Directory and .env retained."
fi
EOF
    chmod +x uninstall.sh

    echo "Starting containers..."
    docker compose up -d

    echo "=========================================="
    echo "🚀 Installation Complete!"
    echo "Dashboard URL: http://$(hostname -I | awk '{print $1}'):${DASHBOARD_PORT}"
    echo ""
    echo "Configuration is stored in: $ENV_FILE"
    echo "To edit settings, run: sudo $0 config"
    echo "=========================================="
}

do_config() {
    check_root
    if [[ ! -f "$ENV_FILE" ]]; then
        echo "Error: $ENV_FILE not found. Run 'install' first."
        exit 1
    fi

    EDITOR="nano"
    if ! command -v nano &> /dev/null; then
        EDITOR="vi"
    fi

    echo "Opening $ENV_FILE in $EDITOR..."
    $EDITOR "$ENV_FILE"

    source "$ENV_FILE"
    WALLET=${WALLET:-$DEFAULT_WALLET}
    POOL=${POOL:-$DEFAULT_POOL}
    WORKER_NAME=${WORKER_NAME:-$DEFAULT_WORKER}
    DASHBOARD_PORT=${DASHBOARD_PORT:-$DEFAULT_PORT}

    echo "Regenerating docker-compose.yml with new configuration..."
    cd "$INSTALL_DIR"
    generate_compose

    echo "Restarting containers..."
    docker compose up -d --force-recreate
    echo "Configuration applied! Dashboard available at http://$(hostname -I | awk '{print $1}'):${DASHBOARD_PORT}"
}

case "$1" in
    install)
        do_install
        ;;
    uninstall)
        if [[ -f "$INSTALL_DIR/uninstall.sh" ]]; then
            bash "$INSTALL_DIR/uninstall.sh"
        else
            echo "Uninstall script not found."
        fi
        ;;
    logs)
        if [[ -f "$INSTALL_DIR/logs.sh" ]]; then
            bash "$INSTALL_DIR/logs.sh"
        else
            echo "Logs script not found."
        fi
        ;;
    config)
        do_config
        ;;
    *)
        echo "Usage: $0 {install|uninstall|logs|config}"
        echo "  install   : Installs Docker, generates files, and starts the miner."
        echo "  uninstall : Stops and removes the containers."
        echo "  logs      : Tails the live mining logs in the terminal."
        echo "  config    : Edits the .env file and restarts the miner."
        exit 1
        ;;
esac
