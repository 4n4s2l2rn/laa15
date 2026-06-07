/**
 * enum_classes.js
 * LAB 15 — Helper: Enumerate Loaded Classes (obfuscation / renamed packages)
 *
 * Use this BEFORE the bypass scripts when you don't know the exact
 * class names (obfuscated APKs, shaded OkHttp, custom TrustManagers).
 *
 * Usage:
 *   frida -U -f b3nac.injuredandroid -l scripts/enum_classes.js --no-pause
 *
 * Then search the output for: okhttp, pin, trust, cert, ssl, tls
 */

Java.perform(function () {
  console.log('[*] Enumerating loaded classes — filtering by security keywords...');
  console.log('[*] Keywords: okhttp | pin | trust | cert | ssl | tls\n');

  const keywords = ['okhttp', 'pin', 'trust', 'cert', 'ssl', 'tls'];

  Java.enumerateLoadedClasses({
    onMatch: function (name) {
      const low = name.toLowerCase();
      if (keywords.some(k => low.includes(k))) {
        console.log('[CLASS]', name);
      }
    },
    onComplete: function () {
      console.log('\n[*] Enumeration complete.');
      console.log('[*] Use the class names above to adapt sslpin_bypass_universal.js');
    }
  });
});
