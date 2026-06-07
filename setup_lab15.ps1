<#
.SYNOPSIS
    LAB 15 — Setup Script (Windows PowerShell)
    Automated setup: frida-server deployment + Burp CA installation

.DESCRIPTION
    Run this script ONCE after launching your Android Studio emulator.
    It will:
      1. Root the emulator and remount /system
      2. Push and start frida-server
      3. (Optional) Install Burp CA into system trust store
      4. Verify everything is ready

.PREREQUISITES
    - Android Studio emulator running (emulator-5554)
    - frida-server binary downloaded and placed next to this script
    - frida 17.9.1 installed on PC (pip install frida frida-tools)
    - (Optional) burp_ca.der exported from Burp Suite

.USAGE
    .\setup_lab15.ps1
    .\setup_lab15.ps1 -SkipCA        # skip certificate installation
    .\setup_lab15.ps1 -BurpCA "C:\path\to\burp_ca.der"

.NOTES
    Tested on: Windows 10/11, frida 17.9.1, Android x86_64 emulator
#>

param(
    [string]$BurpCA   = ".\burp_ca.der",
    [switch]$SkipCA   = $false,
    [string]$FridaBin = ".\frida-server-17.9.1-android-x86_64"
)

# ── Colors ────────────────────────────────────────────────────
function ok  { param($m) Write-Host "[+] $m" -ForegroundColor Green  }
function err { param($m) Write-Host "[-] $m" -ForegroundColor Red    }
function inf { param($m) Write-Host "[*] $m" -ForegroundColor Cyan   }

# ── Banner ────────────────────────────────────────────────────
Write-Host ""
Write-Host "  ██╗      █████╗ ██████╗   ██╗███████╗" -ForegroundColor Magenta
Write-Host "  ██║     ██╔══██╗██╔══██╗ ███║██╔════╝" -ForegroundColor Magenta
Write-Host "  ██║     ███████║██████╔╝ ╚██║███████╗" -ForegroundColor Magenta
Write-Host "  ██║     ██╔══██║██╔══██╗  ██║╚════██║" -ForegroundColor Magenta
Write-Host "  ███████╗██║  ██║██████╔╝  ██║███████║" -ForegroundColor Magenta
Write-Host "  ╚══════╝╚═╝  ╚═╝╚═════╝   ╚═╝╚══════╝" -ForegroundColor Magenta
Write-Host "  Android SSL Pinning Bypass — Setup Script" -ForegroundColor White
Write-Host ""

# ── Step 1: Check emulator ────────────────────────────────────
inf "Step 1: Checking emulator connection..."
$devices = adb devices
if ($devices -match "emulator.*device") {
    ok "Emulator detected"
} else {
    err "No emulator found! Start your Android Studio emulator first."
    exit 1
}

# ── Step 2: Root + remount ────────────────────────────────────
inf "Step 2: Rooting emulator and remounting /system..."
adb root   | Out-Null
Start-Sleep -Seconds 2
adb remount 2>&1 | Out-Null

$rootCheck = adb shell whoami 2>&1
if ($rootCheck -match "root") {
    ok "Running as root"
} else {
    err "Could not get root. Make sure your AVD uses a 'Google APIs' image (not Google Play)."
    err "Relaunch with: emulator.exe -avd <YourAVD> -writable-system -no-snapshot"
    exit 1
}

# ── Step 3: Deploy frida-server ───────────────────────────────
inf "Step 3: Deploying frida-server..."

if (-not (Test-Path $FridaBin)) {
    err "frida-server binary not found: $FridaBin"
    err "Download from: https://github.com/frida/frida/releases/tag/17.9.1"
    err "File needed: frida-server-17.9.1-android-x86_64.xz (extract with 7-Zip)"
    exit 1
}

adb push $FridaBin /data/local/tmp/frida-server | Out-Null
adb shell chmod 755 /data/local/tmp/frida-server | Out-Null
ok "frida-server pushed to /data/local/tmp/"

# Kill any existing instance
adb shell "pkill -f frida-server" 2>&1 | Out-Null
Start-Sleep -Seconds 1

# Start frida-server in background
adb shell "/data/local/tmp/frida-server &" | Out-Null
Start-Sleep -Seconds 2

# Verify it's running
$fridaProc = adb shell "ps | grep frida" 2>&1
if ($fridaProc -match "frida") {
    ok "frida-server is running"
} else {
    err "frida-server did not start. Check the binary version matches frida $((frida --version))."
}

# ── Step 4: Install Burp CA (optional) ───────────────────────
if (-not $SkipCA) {
    inf "Step 4: Installing Burp Suite CA certificate..."

    if (-not (Test-Path $BurpCA)) {
        inf "burp_ca.der not found at '$BurpCA' — skipping CA installation."
        inf "To install later: run this script with -BurpCA 'path\to\burp_ca.der'"
    } else {
        # Check if openssl is available
        $opensslPath = Get-Command openssl -ErrorAction SilentlyContinue
        if (-not $opensslPath) {
            err "openssl not found. Install Git for Windows (includes openssl) or run:"
            err "  winget install Git.Git"
            inf "Skipping CA installation."
        } else {
            # Convert DER to PEM
            openssl x509 -inform DER -in $BurpCA -out burp_ca.pem 2>&1 | Out-Null

            # Get hash
            $hash = (openssl x509 -inform PEM -subject_hash_old -in burp_ca.pem 2>&1)[0].Trim()
            $certFile = "$hash.0"

            Copy-Item burp_ca.pem $certFile
            adb push $certFile /system/etc/security/cacerts/ | Out-Null
            adb shell chmod 644 /system/etc/security/cacerts/$certFile | Out-Null

            ok "Burp CA installed as /system/etc/security/cacerts/$certFile"
            inf "Rebooting emulator to apply certificate..."
            adb reboot | Out-Null
            Start-Sleep -Seconds 8
            adb root   | Out-Null
            Start-Sleep -Seconds 2
            adb shell "/data/local/tmp/frida-server &" | Out-Null
            Start-Sleep -Seconds 2
            ok "Emulator rebooted and frida-server restarted"
        }
    }
} else {
    inf "Step 4: Skipped (CA installation)"
}

# ── Step 5: Final verification ────────────────────────────────
inf "Step 5: Final verification..."
Write-Host ""

$fridaVer = frida --version 2>&1
ok "Frida PC version   : $fridaVer"

$processes = frida-ps -Uai 2>&1 | Select-String "injured"
if ($processes) {
    ok "InjuredAndroid     : detected on device"
    ok "Package            : b3nac.injuredandroid"
} else {
    inf "InjuredAndroid not running yet — launch it from the emulator"
}

Write-Host ""
Write-Host "══════════════════════════════════════════════" -ForegroundColor Green
Write-Host " Setup complete! Run the bypass with:" -ForegroundColor Green
Write-Host "" 
Write-Host "   frida -U -f b3nac.injuredandroid \" -ForegroundColor Yellow
Write-Host "     -l scripts\sslpin_bypass_universal.js \" -ForegroundColor Yellow
Write-Host "     --no-pause" -ForegroundColor Yellow
Write-Host "══════════════════════════════════════════════" -ForegroundColor Green
Write-Host ""
