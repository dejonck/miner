<div align="center">
  <h1>⬢ XMR Mining Control Center</h1>
  <p><strong>A sleek, Dockerized Monero miner with a live, animated web dashboard.</strong></p>
  
  [![Docker](https://img.shields.io/badge/Docker-Enabled-blue?logo=docker)](https://www.docker.com/)
  [![Monero](https://img.shields.io/badge/Monero-XMR-orange)](https://www.getmonero.org/)
  [![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
  [![Platform](https://img.shields.io/badge/Platform-Linux-lightgrey?logo=linux)](https://www.debian.org/)
</div>

<br/>

Transform any spare Linux machine (yes, even that 10-year-old laptop in your closet) into a professional Monero mining rig. This project packages the powerful XMRig mining engine, a real-time monitoring dashboard, and CPU temperature tracking into a single, easy-to-use Docker deployment.

No more staring at terminal text. Just run one script and open your browser.

## ✨ Features

- **🚀 One-Click Install:** Automates Docker installation, configuration, and container deployment.
- **📊 Fancy Live Dashboard:** A dark-themed, animated UI inspired by professional crypto dashboards (using Chart.js).
- **🌡️ Real-time CPU Temp:** Mounts host sensors to display your actual CPU temperature in the browser.
- **📜 Live Logs:** Click a button in the dashboard to watch mining logs scroll in real-time.
- **🛡️ Secure by Default:** Wallet and pool settings are isolated in a `.env` file, not hardcoded into the script.
- **⚙️ Easy Configuration:** Change your wallet or pool without touching the script. Just run the `config` command.

## 📸 Screenshots

*(Add a screenshot of your dashboard here! It makes the repository 10x more appealing.)*

## 🛠️ Prerequisites

- **OS:** Debian, Ubuntu, or any Debian-based Linux distribution.
- **Hardware:** 
  - A CPU with AES-NI support (almost any Intel/AMD CPU from the last 10 years).
  - **RAM:** At least 3GB of *free* memory is highly recommended. Monero's RandomX algorithm requires ~2.3GB of RAM just for the mining dataset.
- **Permissions:** Root/sudo access.

## 🚀 Quick Start

1. **Clone the repository:**
   ```bash
   git clone https://github.com/dejonck/miner.git
   cd miner
   ```
2. Make the installer executable:
   ```bash
   chmod +x monero-docker.sh
   ```
3. Run the installer:
   ```bash
   sudo ./monero-docker.sh install
   ```

This will create the necessary folders, generate the dashboard, and start the miner in the background.

Access your Dashboard:
Open your web browser and navigate to:
http://YOUR_IP_ADDRESS:23472

## ⚙️ Configuration
We keep your wallet address safe. On the first run, the script generates a .env file.

To change your wallet, pool, or worker name:
   ```bash
   sudo ./monero-docker.sh config
   ```
This will open the .env file in your default text editor. Save and exit, and the script will automatically restart the miner with the new settings!

## 🕹️ Management Commands
Manage the entire stack with the master script:

| Command | Action |
| :--- | :--- |
| `sudo ./monero-docker.sh install` | Updates files and starts/restarts the containers. |
| `sudo ./monero-docker.sh config` | Opens the `.env` file to edit your wallet/pool. |
| `sudo ./monero-docker.sh logs` | Streams the raw mining logs in your terminal. |
| `sudo ./monero-docker.sh uninstall` | Stops and removes all containers and files. |

## ⚠️ Important Notes on Monero Mining
Memory is King: If you are running this on a machine with 4GB of RAM, the OS and Docker will use some. If your miner keeps restarting, you are likely Out Of Memory (OOM). The script restricts the miner to 2800M to prevent your host system from crashing.

Pool Selection: The default pool is MoneroOcean (gulf.moneroocean.stream:10128). MoneroOcean is great because it supports algo-switching (mining whatever is most profitable for your CPU and paying out in XMR).

Earnings: This is CPU mining. Do not expect to get rich. It is designed for hobbyists, learning, and supporting the Monero network.

Hardware Limits: Mining will push your CPU to 100% load. Ensure your laptop or PC has adequate cooling! Keep an eye on the CPU temperature on the dashboard.

## 🤝 Contributing
Pull requests are welcome. For major changes, please open an issue first to discuss what you would like to change.

## 📜 License
Distributed under the MIT License. See LICENSE for more information.
