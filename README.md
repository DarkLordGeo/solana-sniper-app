# Solana Sniper

Watches new Pump.fun tokens on Solana, shows their risks, and lets you practise trading them with
simulated money. **Paper trading only:** it never asks for a wallet or a private key and cannot send
transactions. A low risk score does not mean that a token is safe, and simulated results say nothing
certain about real ones.

## Install

**Linux** (terminal):

```sh
curl -fsSL https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main/install.sh | sh
```

**Windows 10 or 11** (PowerShell):

```powershell
irm https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main/install.ps1 | iex
```

You need no other software. The application runs in Docker; if Docker is missing, the installer asks
and then installs it. On Windows this may need one restart, after which the installation continues by
itself. You can read both scripts here before running them.

It then opens at http://127.0.0.1:8788. To use another port:

- Linux: `curl -fsSL https://raw.githubusercontent.com/DarkLordGeo/solana-sniper-app/main/install.sh | SNIPER_PORT=8790 sh`
- Windows: run `$env:SNIPER_PORT = 8790` first, then the install line

## Live data

It starts with Solana's free public service, which often refuses or drops connections. For steadier
data, add your own Solana service under **Settings**.

## Everyday use

| | Linux | Windows |
|---|---|---|
| Open | `~/.local/bin/sniper start` | the Solana Sniper icon on the desktop |
| Stop | `~/.local/bin/sniper stop` | `& "$env:LOCALAPPDATA\SolanaSniper\sniper.cmd" stop` |
| Update | `~/.local/bin/sniper update` | `& "$env:LOCALAPPDATA\SolanaSniper\sniper.cmd" update` |
| Remove with all data | `~/.local/bin/sniper uninstall` | `& "$env:LOCALAPPDATA\SolanaSniper\sniper.cmd" uninstall` |

Removing it leaves Docker installed.

## Your data

Paper trades, settings and any keys you enter stay on your PC, and only your PC can open the
application. It contacts the Solana service you use, and public services for prices and token details.
Recorded market trades are deleted after 72 hours.

## Requirements

A 64-bit Intel or AMD processor. On Windows, virtualization must be switched on in the BIOS/UEFI; the
installer tells you if it is not.
