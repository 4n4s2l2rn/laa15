# LAB 15 — Analyse Dynamique Android : Inspection TLS/HTTPS & SSL Pinning Bypass

> **Objectif** : Intercepter le trafic HTTPS chiffré d'une application Android en neutralisant les mécanismes de SSL pinning via Frida, puis observer les requêtes en clair dans Burp Suite.

---

## Environnement utilisé

| Composant | Version / Détail |
|---|---|
| OS | Windows 10/11 |
| Python | 3.14.x |
| Frida (PC) | 17.9.1 |
| ADB | 37.0.0 |
| Émulateur | Android Studio AVD — Android 10/11, x86_64 |
| Application cible | **InjuredAndroid** (`b3nac.injuredandroid`) |
| Proxy | Burp Suite Community / Pro |

---

## Structure du dépôt

```
lab15-android-ssl-pinning/
│
├── scripts/
│   ├── sslpin_bypass_universal.js   # Bypass SSL pinning Java (principal)
│   ├── sslpin_bypass_native.js      # Bypass SSL pinning natif (BoringSSL/OpenSSL)
│   └── enum_classes.js              # Helper : énumération des classes chargées
│
├── apk/                             # Dossier pour l'APK (non versionné — voir .gitignore)
├── setup_lab15.ps1                  # Script PowerShell de configuration automatique
├── .gitignore
└── README.md
```

---

## Prérequis

### Logiciels à installer

- [Python 3.8+](https://www.python.org/downloads/)
- [Android Platform Tools (ADB)](https://developer.android.com/tools/releases/platform-tools)
- [Android Studio](https://developer.android.com/studio) avec un AVD configuré
- [Burp Suite Community](https://portswigger.net/burp/communitydownload)
- [7-Zip](https://www.7-zip.org/) pour extraire `.xz`
- [Git for Windows](https://git-scm.com/) (inclut OpenSSL)

### Installer Frida

```powershell
python -m pip install --upgrade frida frida-tools
frida --version   # doit afficher 17.9.1
```

### Télécharger le frida-server

Rendez-vous sur :
**https://github.com/frida/frida/releases/tag/17.9.1**

Téléchargez : `frida-server-17.9.1-android-x86_64.xz`
Extrayez avec 7-Zip et placez le binaire à la racine du projet.

### Télécharger l'APK InjuredAndroid

**https://github.com/B3nac/InjuredAndroid/releases**
Téléchargez : `InjuredAndroid-v1.0.12-release.apk` et placez-le dans `apk/`.

---

## Étapes du Lab

### Étape 1 — Préparer l'émulateur Android Studio

#### 1.1 Créer un AVD compatible

```
Android Studio → Device Manager → Create Device
  → Modèle    : Pixel 4
  → Image     : Android 10 ou 11 — "Google APIs" (PAS "Google Play")
  → Arch      : x86_64
```

> ⚠️ Les images "Google Play" bloquent le root. Utilisez impérativement "Google APIs".

#### 1.2 Lancer avec système writable

```powershell
# Lister les AVDs disponibles
C:\Users\<vous>\AppData\Local\Android\Sdk\emulator\emulator.exe -list-avds

# Lancer avec système modifiable
emulator.exe -avd Pixel_4_API_30 -writable-system -no-snapshot
```

#### 1.3 Vérifier la connexion ADB

```powershell
adb devices
# Attendu : emulator-5554   device
```

---

### Étape 2 — Déployer frida-server

```powershell
# Rooter l'émulateur
adb root
adb remount

# Vérifier l'architecture
adb shell getprop ro.product.cpu.abi
# Attendu : x86_64

# Pousser le binaire
adb push frida-server-17.9.1-android-x86_64 /data/local/tmp/frida-server
adb shell chmod 755 /data/local/tmp/frida-server

# Lancer frida-server en arrière-plan
adb shell "/data/local/tmp/frida-server &"

# Vérifier
frida-ps -Uai
```

> 💡 Le script `setup_lab15.ps1` automatise toutes ces étapes.

---

### Étape 3 — Installer InjuredAndroid

```powershell
adb install apk\InjuredAndroid-v1.0.12-release.apk

# Vérifier l'installation
adb shell pm list packages | findstr injured
# Attendu : package:b3nac.injuredandroid
```

---

### Étape 4 — Configurer Burp Suite et le certificat CA

#### 4.1 Démarrer Burp Suite

```
Burp Suite → Proxy → Proxy settings
  → Binding : 127.0.0.1:8080
  → Intercept ON
```

#### 4.2 Exporter le certificat CA

```
Burp Suite → Proxy → Proxy settings
  → Import / Export CA Certificate
  → Export → Certificate in DER format → burp_ca.der
```

#### 4.3 Convertir et installer la CA dans le store système

```powershell
# Convertir DER → PEM
openssl x509 -inform DER -in burp_ca.der -out burp_ca.pem

# Obtenir le hash (notez la valeur affichée, ex: 9a5ba575)
openssl x509 -inform PEM -subject_hash_old -in burp_ca.pem

# Renommer et pousser (remplacez 9a5ba575 par votre hash)
copy burp_ca.pem 9a5ba575.0
adb push 9a5ba575.0 /system/etc/security/cacerts/
adb shell chmod 644 /system/etc/security/cacerts/9a5ba575.0

# Redémarrer pour appliquer
adb reboot
```

#### 4.4 Rediriger le trafic vers Burp

```powershell
# Après reboot — relancer frida-server
adb root
adb shell "/data/local/tmp/frida-server &"

# Tunneliser le port
adb reverse tcp:8080 tcp:8080
```

Sur l'émulateur Android :
```
Paramètres → Wi-Fi → AndroidWifi (appui long) → Modifier
  → Options avancées → Proxy → Manuel
  → Hôte : 127.0.0.1   Port : 8080
  → Enregistrer
```

---

### Étape 5 — Lancer le SSL Pinning Bypass

```powershell
frida -U -f b3nac.injuredandroid -l scripts\sslpin_bypass_universal.js --no-pause
```

#### Sortie attendue dans la console Frida

```
[+] SSL bypass: SSLContext.init patched
[+] SSL bypass: Injected permissive TrustManager
[+] SSL bypass: X509TrustManager patches attempted
[+] SSL bypass: com.android.org.conscrypt.TrustManagerImpl patched
[+] SSL bypass: okhttp3.CertificatePinner.check skip
[+] SSL bypass: WebView onReceivedSslError -> proceed
[*] ================================================
[+] Universal SSL pinning bypass installed
[*] ================================================
```

---

### Étape 6 — Déclencher le trafic HTTPS (Flag 11)

Dans l'émulateur, ouvrez **InjuredAndroid** :

```
→ Flag 11 "Secure Login"
→ Entrez n'importe quel identifiant / mot de passe
→ Appuyez sur LOGIN
```

Dans **Burp Suite → HTTP History**, vous verrez la requête POST vers Firebase en clair :

```
POST /users.json?auth=AIzaSy... HTTP/1.1
Host: injuredandroid.firebaseio.com
Content-Type: application/json
User-Agent: Dalvik/2.1.0 (Linux; Android 11)

{"email":"test@test.com","password":"test123"}
```

---

### Étape 7 (Avancée) — Bypass natif si le script Java est insuffisant

Si aucune requête n'apparaît dans Burp malgré le bypass Java, l'app effectue le pinning dans une librairie native.

#### 7.1 Découvrir les symboles natifs actifs

```powershell
frida-trace -U -i "SSL_*" -i "X509_*" b3nac.injuredandroid
```

#### 7.2 Lancer le bypass combiné Java + natif

```powershell
frida -U -f b3nac.injuredandroid `
  -l scripts\sslpin_bypass_universal.js `
  -l scripts\sslpin_bypass_native.js `
  --no-pause
```

#### 7.3 Énumérer les classes en cas d'obfuscation

```powershell
frida -U -f b3nac.injuredandroid -l scripts\enum_classes.js --no-pause
# Cherchez dans la sortie : okhttp, pin, trust, cert
# Adaptez les noms de classes dans sslpin_bypass_universal.js
```

---

## Description des scripts

### `scripts/sslpin_bypass_universal.js`

Script principal Java. Contourne 5 mécanismes de pinning :

| # | Mécanisme ciblé | Technique appliquée |
|---|---|---|
| 1 | `SSLContext.init` | Injection d'un `TrustManager` permissif si absent |
| 2 | Toutes implémentations `X509TrustManager` | `enumerateLoadedClasses` + patch `checkServerTrusted` |
| 3 | Conscrypt `TrustManagerImpl` (Android 7+) | Patch de `checkTrusted` / `verifyChain` |
| 4 | OkHttp 3/4 `CertificatePinner.check` | Remplacement par une no-op |
| 5 | `WebViewClient.onReceivedSslError` | Appel forcé de `handler.proceed()` |

### `scripts/sslpin_bypass_native.js`

Bypass natif BoringSSL/OpenSSL. À utiliser quand le pinning est implémenté dans un fichier `.so` :

- `SSL_get_verify_result` → retour forcé `X509_V_OK` (0)
- `X509_verify_cert` → retour forcé success (1)

### `scripts/enum_classes.js`

Helper de découverte. Liste toutes les classes chargées contenant les mots-clés `okhttp`, `pin`, `trust`, `cert`, `ssl`, `tls`. Indispensable pour les APKs obfusqués ou avec OkHttp renommé.

### `setup_lab15.ps1`

Script PowerShell qui automatise l'intégralité de la configuration :

```powershell
# Utilisation de base
.\setup_lab15.ps1

# Sans installation du certificat CA
.\setup_lab15.ps1 -SkipCA

# Avec chemin explicite vers le certificat Burp
.\setup_lab15.ps1 -BurpCA "C:\Users\Admin\Downloads\burp_ca.der"
```

---

## Dépannage

### `error: unable to connect to remote frida-server`

```powershell
adb devices                     # doit afficher "device" (pas "unauthorized")
adb shell ps | findstr frida    # frida-server doit apparaître dans la liste
adb forward tcp:27042 tcp:27042
adb forward tcp:27043 tcp:27043
```

> La version du client Frida (PC) et du serveur (Android) doivent être **strictement identiques**.

### `adb remount` échoue — "Read-only file system"

```powershell
# Relancer l'émulateur avec le flag requis
emulator.exe -avd <NomAVD> -writable-system -no-snapshot
```

### Pas de trafic dans Burp malgré les hooks

1. Vérifier le proxy Wi-Fi sur l'émulateur (`127.0.0.1:8080`)
2. Exécuter `adb reverse tcp:8080 tcp:8080`
3. Vérifier la présence du certificat CA dans `/system/etc/security/cacerts/`
4. Ajouter le script natif : `-l scripts\sslpin_bypass_native.js`
5. Vérifier que l'app n'utilise pas Cronet (pile réseau Chrome) — tracer `SSL_*`

### L'app crash au démarrage avec `-f` (spawn)

```powershell
# Passer en mode attach (app déjà ouverte)
frida -U -n "b3nac.injuredandroid" -l scripts\sslpin_bypass_universal.js
```

### Classes OkHttp introuvables (package renommé / obfuscation)

```powershell
frida -U -f b3nac.injuredandroid -l scripts\enum_classes.js --no-pause
# Adapter le nom de classe trouvé dans sslpin_bypass_universal.js
```

---

## Livrables attendus (TP)

- [ ] Capture de `frida --version` et `frida-ps -Uai`
- [ ] Scripts utilisés (déjà dans ce dépôt)
- [ ] Screenshot Burp Suite HTTP History montrant une requête HTTPS (URL + en-têtes + corps)
- [ ] Journal console Frida avec au moins une ligne `[+] SSL bypass:`
- [ ] (Bonus) Sortie de `frida-trace` sur les symboles `SSL_*`

---

## Références

- [Frida Documentation](https://frida.re/docs/)
- [InjuredAndroid — B3nac](https://github.com/B3nac/InjuredAndroid)
- [Burp Suite — Export CA Certificate](https://portswigger.net/burp/documentation/desktop/tools/proxy/options)
- [Android Network Security Config](https://developer.android.com/training/articles/security-config)
- [Frida Releases](https://github.com/frida/frida/releases)

---

## Bonnes pratiques

> - Chargez le **minimum de hooks nécessaires** pour éviter les effets de bord.
> - **Arrêtez frida-server** et **retirez la CA Burp** après chaque session de test.
> - Ne committez jamais de fichiers `.der`, `.pem` ou de binaires frida-server dans le dépôt.
> - Documentez la version exacte de l'APK testée dans vos livrables.
> - Ce lab est réalisé dans un cadre **pédagogique** sur une application de test dédiée.
