/**
 * sslpin_bypass_native.js
 * LAB 15 — Native SSL Pinning Bypass (BoringSSL / OpenSSL)
 *
 * Use this script when the Java bypass has no effect and the app
 * performs certificate pinning in a native library (.so).
 *
 * Targets:
 *  - SSL_get_verify_result  → forces X509_V_OK (return 0)
 *  - SSL_CTX_set_verify     → disables verification flags
 *  - X509_verify_cert       → forces success return
 *
 * Usage (combined with universal bypass):
 *   frida -U -f b3nac.injuredandroid \
 *     -l scripts/sslpin_bypass_universal.js \
 *     -l scripts/sslpin_bypass_native.js \
 *     --no-pause
 *
 * Discovery first (run frida-trace to find active TLS symbols):
 *   frida-trace -U -i "SSL_*" -i "X509_*" b3nac.injuredandroid
 */

function hookNative(name, lib) {
  const addr = Module.findExportByName(lib || null, name);
  if (!addr) {
    console.log('[*] Symbol not found:', name, lib ? 'in ' + lib : '(any lib)');
    return;
  }

  Interceptor.attach(addr, {
    onEnter(args) {
      // Useful for debugging: log the call
      // console.log('[>]', name, 'called');
    },
    onLeave(rv) {
      if (name === 'SSL_get_verify_result') {
        console.log('[+] Native bypass: SSL_get_verify_result -> X509_V_OK (0)');
        rv.replace(ptr(0)); // 0 = X509_V_OK
      }
      if (name === 'X509_verify_cert') {
        console.log('[+] Native bypass: X509_verify_cert -> success (1)');
        rv.replace(ptr(1)); // 1 = success
      }
    }
  });

  console.log('[+] Hooked native symbol:', name);
}

// ──────────────────────────────────────────────────────────────
// Hook targets — adapt lib name if the app embeds its own libssl
// ──────────────────────────────────────────────────────────────
hookNative('SSL_get_verify_result', 'libssl.so');
hookNative('X509_verify_cert',      'libcrypto.so');

// Uncomment if needed:
// hookNative('SSL_CTX_set_verify', 'libssl.so');
// hookNative('SSL_set_verify',     'libssl.so');

console.log('[+] Native SSL bypass script loaded');
